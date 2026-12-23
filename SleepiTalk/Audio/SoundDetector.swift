import AVFoundation
import SoundAnalysis

struct DetectedEvent: Sendable {
    let kind: EventKind
    let start: Date
    let duration: TimeInterval
    let confidence: Double
    let clipFileName: String?
}

enum DetectorError: LocalizedError {
    case noInput
    var errorDescription: String? { "Kein Mikrofon verfügbar." }
}

/// Listens to the microphone, classifies sounds with Apple's built-in classifier
/// and writes a short clip (with pre-roll) for every detected talking / snoring / coughing event.
///
/// All mutable state is confined to `queue`.
final class SoundDetector: NSObject, SNResultsObserving, @unchecked Sendable {
    /// Maps identifiers of Apple's built-in sound classifier (version1) to our categories.
    static let labelMap: [String: EventKind] = [
        "speech": .talking,
        "whispering": .talking,
        "shout": .talking,
        "yell": .talking,
        "laughter": .talking,
        "snoring": .snoring,
        "cough": .coughing,
        "sneeze": .coughing,
        "throat_clearing": .coughing,
    ]

    static let preRollSeconds: Double = 2.5

    var onEvent: (@MainActor (DetectedEvent) -> Void)?
    /// Average loudness (dBFS) of a finished minute, counted from `listenFrom`.
    var onMinute: (@MainActor (_ minute: Int, _ dbfs: Double) -> Void)?
    var onStatus: (@MainActor (_ level: Float, _ live: EventKind?) -> Void)?

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "de.sleepitalk.analysis", qos: .userInitiated)
    private var analyzer: SNAudioStreamAnalyzer?
    private var format: AVAudioFormat?
    private var framePosition: AVAudioFramePosition = 0
    private var listenFrom = Date()
    private var folder = URL.temporaryDirectory
    private var sensitivity: Sensitivity = .medium
    private var isRunning = false

    private var preRoll: [AVAudioPCMBuffer] = []
    private var preRollFrames: AVAudioFrameCount = 0
    private var active: ActiveEvent?
    private var liveKind: EventKind?
    private var liveKindSeen = Date.distantPast
    private var level: Float = 0
    private var lastStatus = Date.distantPast
    private var minute = 0
    private var minuteEnergy: Double = 0
    private var minuteBuffers = 0
    private var observers: [NSObjectProtocol] = []

    private struct ActiveEvent {
        let kind: EventKind
        let start: Date
        var lastSeen: Date
        var confidence: Double
        let fileName: String
        let file: AVAudioFile?
        var writtenFrames: AVAudioFramePosition
    }

    // MARK: - Lifecycle

    func start(folder: URL, listenFrom: Date, sensitivity: Sensitivity) throws {
        self.folder = folder
        self.listenFrom = listenFrom
        self.sensitivity = sensitivity

        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
        try session.setActive(true)

        let input = engine.inputNode
        let fmt = input.outputFormat(forBus: 0)
        guard fmt.sampleRate > 0, fmt.channelCount > 0 else { throw DetectorError.noInput }
        format = fmt

        let analyzer = SNAudioStreamAnalyzer(format: fmt)
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.overlapFactor = 0.5
        try analyzer.add(request, withObserver: self)
        self.analyzer = analyzer

        isRunning = true
        input.installTap(onBus: 0, bufferSize: 4096, format: fmt) { [weak self] buffer, _ in
            guard let self, let copy = buffer.deepCopy() else { return }
            self.queue.async { self.process(copy) }
        }
        engine.prepare()
        try engine.start()
        registerNotifications()
    }

    /// Stops listening and flushes a running event. Returns the flushed event (if any).
    @discardableResult
    func stop() -> DetectedEvent? {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        let last: DetectedEvent? = queue.sync {
            isRunning = false
            analyzer?.completeAnalysis()
            analyzer = nil
            return finishActive(notify: false)
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        return last
    }

    private func registerNotifications() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let self,
                  let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            try? AVAudioSession.sharedInstance().setActive(true)
            try? self.engine.start()
        })
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, !self.engine.isRunning else { return }
            try? self.engine.start()
        })
    }

    // MARK: - Audio processing (on queue)

    private func process(_ buffer: AVAudioPCMBuffer) {
        guard isRunning, let format else { return }
        let now = Date()
        let position = framePosition
        framePosition += AVAudioFramePosition(buffer.frameLength)
        level = max(buffer.normalizedLevel, level * 0.85)

        if now >= listenFrom {
            analyzer?.analyze(buffer, atAudioFramePosition: position)
            measure(buffer, at: now)

            if var ev = active {
                let maxFrames = AVAudioFramePosition(ev.kind.maxClipSeconds * format.sampleRate)
                if let file = ev.file, ev.writtenFrames < maxFrames {
                    try? file.write(from: buffer)
                    ev.writtenFrames += AVAudioFramePosition(buffer.frameLength)
                    active = ev
                }
                if now.timeIntervalSince(ev.lastSeen) > ev.kind.mergeGap {
                    finishActive(notify: true)
                }
            }

            preRoll.append(buffer)
            preRollFrames += buffer.frameLength
            let maxPreRoll = AVAudioFrameCount(Self.preRollSeconds * format.sampleRate)
            while preRollFrames > maxPreRoll, let first = preRoll.first {
                preRollFrames -= first.frameLength
                preRoll.removeFirst()
            }
        }

        if now.timeIntervalSince(liveKindSeen) > 2 { liveKind = nil }
        if now.timeIntervalSince(lastStatus) > 0.25 {
            lastStatus = now
            let lvl = level, live = liveKind, cb = onStatus
            Task { @MainActor in cb?(lvl, live) }
        }
    }

    private func measure(_ buffer: AVAudioPCMBuffer, at now: Date) {
        let current = Int(now.timeIntervalSince(listenFrom) / 60)
        if current != minute {
            if minuteBuffers > 0 {
                let db = 10 * log10(max(minuteEnergy / Double(minuteBuffers), 1e-12))
                let finished = minute, cb = onMinute
                Task { @MainActor in cb?(finished, db) }
            }
            minute = current
            minuteEnergy = 0
            minuteBuffers = 0
        }
        minuteEnergy += Double(buffer.meanSquare)
        minuteBuffers += 1
    }

    func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let result = result as? SNClassificationResult else { return }
        let hits: [(EventKind, Double)] = result.classifications.compactMap { c in
            guard let kind = Self.labelMap[c.identifier] else { return nil }
            return (kind, c.confidence)
        }
        queue.async { self.handle(hits) }
    }

    func request(_ request: SNRequest, didFailWithError error: Error) {
        print("Sound analysis failed: \(error)")
    }

    private func handle(_ hits: [(EventKind, Double)]) {
        let now = Date()
        guard isRunning, now >= listenFrom else { return }
        let offset = sensitivity.thresholdOffset
        let passing = hits.filter { $0.1 >= $0.0.baseThreshold + offset }
        // Several labels of the same kind can fire; pick the strongest overall.
        guard let best = passing.max(by: { $0.1 < $1.1 }) else { return }
        let (kind, confidence) = best
        liveKind = kind
        liveKindSeen = now

        if var ev = active, ev.kind == kind {
            ev.lastSeen = now
            ev.confidence = max(ev.confidence, confidence)
            active = ev
            return
        }
        if active != nil { finishActive(notify: true) }
        beginEvent(kind: kind, confidence: confidence, at: now)
    }

    private func beginEvent(kind: EventKind, confidence: Double, at now: Date) {
        guard let format else { return }
        let fileName = "\(kind.rawValue)-\(Int(now.timeIntervalSince1970))-\(UUID().uuidString.prefix(4)).m4a"
        let url = folder.appending(path: fileName)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        let file = try? AVAudioFile(forWriting: url, settings: settings,
                                    commonFormat: format.commonFormat, interleaved: format.isInterleaved)
        var written: AVAudioFramePosition = 0
        for b in preRoll {
            try? file?.write(from: b)
            written += AVAudioFramePosition(b.frameLength)
        }
        // The classifier window is ~1 s, so the sound started roughly a second ago.
        active = ActiveEvent(kind: kind, start: now.addingTimeInterval(-1), lastSeen: now,
                             confidence: confidence, fileName: fileName, file: file, writtenFrames: written)
    }

    @discardableResult
    private func finishActive(notify: Bool) -> DetectedEvent? {
        guard let ev = active else { return nil }
        active = nil
        ev.file?.close()
        let event = DetectedEvent(
            kind: ev.kind,
            start: ev.start,
            duration: max(1, ev.lastSeen.timeIntervalSince(ev.start)),
            confidence: ev.confidence,
            clipFileName: ev.file == nil ? nil : ev.fileName
        )
        if notify {
            let cb = onEvent
            Task { @MainActor in cb?(event) }
        }
        return event
    }
}

extension AVAudioPCMBuffer {
    func deepCopy() -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let src = UnsafeMutableAudioBufferListPointer(mutableAudioBufferList)
        let dst = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (s, d) in zip(src, dst) {
            guard let sData = s.mData, let dData = d.mData else { continue }
            memcpy(dData, sData, Int(min(s.mDataByteSize, d.mDataByteSize)))
        }
        return copy
    }

    var meanSquare: Float {
        guard let data = floatChannelData, frameLength > 0 else { return 0 }
        let samples = data[0]
        var sum: Float = 0
        for i in 0..<Int(frameLength) { sum += samples[i] * samples[i] }
        return sum / Float(frameLength)
    }

    /// Rough loudness in 0...1 (‑60 dB … 0 dB).
    var normalizedLevel: Float {
        let rms = sqrt(meanSquare)
        let db = 20 * log10(max(rms, 0.000_001))
        return min(1, max(0, (db + 60) / 60))
    }
}
