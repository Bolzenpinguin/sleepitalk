#if DEBUG
import AVFoundation
import Foundation
import SwiftData

/// Creates a fake night (with synthetic audio clips) to try out the morning screens
/// without sleeping 8 hours.
enum DemoData {
    /// Five weeks of nights without audio to try out the trends.
    @MainActor
    static func insertHistory(into context: ModelContext) {
        let cal = Calendar.current
        var rng = SeededRandom(seed: 7)
        for back in 1...35 where back % 9 != 0 {
            let evening = cal.date(bySettingHour: 23, minute: 0, second: 0,
                                   of: cal.date(byAdding: .day, value: -back, to: .now)!)!
            let night = Night(startedAt: evening.addingTimeInterval((rng.next() - 0.4) * 5400), delayMinutes: 15)
            night.endedAt = night.listeningFrom.addingTimeInterval((6.5 + rng.next() * 2) * 3600)
            night.isProcessed = true
            night.summary = "Demo-Nacht"
            night.mood = Mood(rawValue: 1 + Int(rng.next() * 4.99))
            let alcohol = rng.next() > 0.65
            night.factors = Set(Factor.allCases.filter { $0 == .alcohol ? alcohol : rng.next() > 0.8 })
            night.noiseLevels = (0..<Int(night.listenedDuration / 60)).map { _ in -65 + rng.next() * 20 }
            context.insert(night)
            func add(_ kind: EventKind, _ duration: Double) {
                let event = SoundEvent(kind: kind, start: night.listeningFrom.addingTimeInterval(rng.next() * 20_000),
                                       duration: duration, confidence: 0.8, clipFileName: nil)
                context.insert(event)
                night.events.append(event)
            }
            for _ in 0..<(alcohol ? 5 : 2) { add(.snoring, 300 + rng.next() * 900) }
            for _ in 0..<Int(rng.next() * 6) { add(.talking, 3 + rng.next() * 10) }
        }
        try? context.save()
    }

    @MainActor
    @discardableResult
    static func insertNight(into context: ModelContext) -> Night {
        let cal = Calendar.current
        let start = cal.date(bySettingHour: 23, minute: 10, second: 0,
                             of: cal.date(byAdding: .day, value: -1, to: .now)!)!
        let night = Night(startedAt: start, delayMinutes: 15)
        night.endedAt = start.addingTimeInterval(7.5 * 3600)
        night.noiseLevels = (0..<435).map { m in
            (200..<215).contains(m) ? Night.missingLevel : -62 + 14 * abs(sin(Double(m) / 40)) + Double(m % 7)
        }
        context.insert(night)
        let folder = ClipStorage.folder(for: night.id)

        let samples: [(EventKind, Double, Double, String?)] = [
            (.snoring, 0.8, 600, nil),
            (.talking, 1.9, 6, "Nein, die Pinguine müssen zuerst …"),
            (.coughing, 2.4, 2, nil),
            (.snoring, 3.0, 1500, nil),
            (.talking, 3.6, 11, "Wo ist mein Fahrrad? Das war doch eben noch hier."),
            (.coughing, 4.1, 3, nil),
            (.snoring, 5.2, 900, nil),
            (.talking, 6.4, 4, ""),
        ]
        for (i, (kind, hour, duration, transcript)) in samples.enumerated() {
            let fileName = "demo-\(i)-\(kind.rawValue).m4a"
            let clipSeconds = min(duration + SoundDetector.preRollSeconds, 10)
            let ok = SynthClip.write(kind: kind, seconds: clipSeconds, seed: UInt64(i + 1),
                                     to: folder.appending(path: fileName))
            let e = SoundEvent(kind: kind, start: night.listeningFrom.addingTimeInterval(hour * 3600),
                               duration: duration, confidence: 0.8, clipFileName: ok ? fileName : nil)
            e.transcript = kind == .talking ? transcript : nil
            context.insert(e)
            night.events.append(e)
        }
        try? context.save()
        Task { await NightAnalyzer.process(night, context: context) }
        return night
    }
}

/// Very rough synthetic stand-ins for the three sound types.
enum SynthClip {
    static func write(kind: EventKind, seconds: Double, seed: UInt64, to url: URL) -> Bool {
        let rate = 22_050.0
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(seconds * rate)),
              let data = buffer.floatChannelData?[0] else { return false }
        buffer.frameLength = buffer.frameCapacity
        var rng = SeededRandom(seed: seed)
        var brown: Double = 0
        var phase: Double = 0

        for i in 0..<Int(buffer.frameLength) {
            let t = Double(i) / rate
            let noise = rng.next() * 2 - 1
            var v: Double
            switch kind {
            case .talking:
                // Gliding "voice" with syllable-like amplitude bursts.
                let pitch = 170 + 40 * sin(2 * .pi * 0.7 * t) + 25 * sin(2 * .pi * 3.1 * t)
                phase += 2 * .pi * pitch / rate
                let voice = sin(phase) + 0.5 * sin(2 * phase) + 0.25 * sin(3 * phase)
                let syllables = max(0, sin(2 * .pi * 3.3 * t)) * max(0, sin(2 * .pi * 0.45 * t + 1))
                v = voice * syllables * 0.35
            case .snoring:
                // Low rumbling noise during the "inhale" half of a 4 s breathing cycle.
                brown = (brown + noise * 0.08) * 0.995
                let breath = max(0, sin(2 * .pi * t / 4))
                let rumble = 1 + 0.6 * sin(2 * .pi * 45 * t)
                v = brown * rumble * pow(breath, 1.5) * 2.5
            case .coughing:
                // Short noise bursts with quick decay.
                let burstStarts = [0.6, 1.0, 2.6, 3.0, 3.35]
                let env = burstStarts.reduce(0) { acc, s in
                    t >= s ? acc + exp(-(t - s) * 18) : acc
                }
                v = noise * env * 0.6
            }
            data[i] = Float(max(-1, min(1, v)))
        }

        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: rate,
            AVNumberOfChannelsKey: 1,
        ]
        do {
            let file = try AVAudioFile(forWriting: url, settings: settings,
                                       commonFormat: .pcmFormatFloat32, interleaved: false)
            try file.write(from: buffer)
            file.close()
            return true
        } catch {
            return false
        }
    }
}
#endif
