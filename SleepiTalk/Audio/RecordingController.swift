import AVFoundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class RecordingController {
    enum Phase: Equatable { case idle, recording, processing }

    var phase: Phase = .idle
    var night: Night?
    var level: Float = 0
    var liveKind: EventKind?
    var errorMessage: String?
    /// Set after a night was processed so the UI can navigate to it.
    var finishedNight: Night?

    private var detector: SoundDetector?
    private let liveActivity = LiveActivityManager()
    private var context: ModelContext?

    func start(delayMinutes: Int, sensitivity: Sensitivity, context: ModelContext) async {
        guard phase == .idle else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "Ohne Mikrofonzugriff kann SleepiTalk nichts aufzeichnen. Bitte in den Einstellungen erlauben."
            return
        }

        let night = Night(startedAt: .now, delayMinutes: delayMinutes)
        context.insert(night)
        try? context.save()

        let detector = SoundDetector()
        detector.onEvent = { [weak self] event in self?.store(event) }
        detector.onStatus = { [weak self] level, live in
            self?.level = level
            self?.liveKind = live
        }

        do {
            try detector.start(folder: ClipStorage.folder(for: night.id),
                               listenFrom: night.listeningFrom,
                               sensitivity: sensitivity)
        } catch {
            context.delete(night)
            try? context.save()
            errorMessage = "Aufnahme konnte nicht gestartet werden: \(error.localizedDescription)"
            return
        }

        self.detector = detector
        self.context = context
        self.night = night
        phase = .recording
        liveActivity.start(night: night)
    }

    func stop() async {
        guard phase == .recording, let night, let context else { return }
        if let last = detector?.stop() { store(last) }
        detector = nil
        night.endedAt = .now
        try? context.save()
        phase = .processing
        liveActivity.markProcessing()
        level = 0
        liveKind = nil

        // Let already queued event callbacks land before we analyse.
        try? await Task.sleep(for: .milliseconds(300))
        await NightAnalyzer.process(night, context: context)

        liveActivity.end()
        self.night = nil
        finishedNight = night
        phase = .idle
    }

    private func store(_ e: DetectedEvent) {
        guard let night, let context else { return }
        let event = SoundEvent(kind: e.kind, start: e.start, duration: e.duration,
                               confidence: e.confidence, clipFileName: e.clipFileName)
        context.insert(event)
        night.events.append(event)
        try? context.save()
        liveActivity.update(night: night)
    }

    /// Nights whose recording was killed (app crash, battery dead) get closed and analysed.
    func recoverUnfinished(_ nights: [Night], context: ModelContext) async {
        guard phase == .idle else { return }
        liveActivity.endStaleActivities()
        for night in nights where night.endedAt == nil {
            night.endedAt = night.events.map(\.end).max() ?? night.listeningFrom
            await NightAnalyzer.process(night, context: context)
        }
    }
}
