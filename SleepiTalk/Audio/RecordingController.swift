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
    /// When the alarm of the running recording rings; nil without an alarm.
    var wakeAt: Date?
    /// Set after a night was processed so the UI can navigate to it.
    var finishedNight: Night?

    private var detector: SoundDetector?
    private let liveActivity = LiveActivityManager()
    private var context: ModelContext?
    private var alarmTask: Task<Void, Never>?

    func start(delayMinutes: Int, sensitivity: Sensitivity, factors: Set<Factor>,
               alarmMinutes: Int?, context: ModelContext) async {
        guard phase == .idle else { return }
        guard await AVAudioApplication.requestRecordPermission() else {
            errorMessage = "Ohne Mikrofonzugriff kann SleepiTalk nichts aufzeichnen. Bitte in den Einstellungen erlauben."
            return
        }

        let night = Night(startedAt: .now, delayMinutes: delayMinutes)
        night.factors = factors
        context.insert(night)
        try? context.save()

        let detector = SoundDetector()
        detector.onEvent = { [weak self] event in self?.store(event) }
        detector.onMinute = { [weak self] minute, db in
            self?.night?.setLevel(db, minute: minute)
            try? self?.context?.save()
        }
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

        wakeAt = nil
        if let alarmMinutes, let date = WakeAlarm.nextDate(minutes: alarmMinutes) {
            do {
                try await WakeAlarm.schedule(at: date)
                if phase == .recording {
                    wakeAt = date
                    alarmTask = Task { [weak self] in
                        guard await WakeAlarm.wasSwitchedOff(ringingAt: date) else { return }
                        // Own task: stop() cancels alarmTask, which must not cancel the analysis.
                        Task { await self?.stop() }
                    }
                } else {
                    WakeAlarm.cancel()
                }
            } catch {
                errorMessage = "Der Wecker konnte nicht gestellt werden. Die Aufnahme läuft trotzdem."
            }
        }
    }

    func stop() async {
        guard phase == .recording, let night, let context else { return }
        alarmTask?.cancel()
        alarmTask = nil
        WakeAlarm.cancel()
        wakeAt = nil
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
        await waitForForeground()
        await NightAnalyzer.process(night, context: context)

        liveActivity.end()
        self.night = nil
        finishedNight = night
        phase = .idle
    }

    /// Without the running microphone iOS suspends the app soon, so transcription has to wait
    /// until the user opens it. If the app gets killed first, `recoverUnfinished` catches up.
    private func waitForForeground() async {
        let activations = NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification)
        guard UIApplication.shared.applicationState == .background else { return }
        for await _ in activations { return }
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
        for night in nights where night.endedAt == nil || !night.isProcessed {
            if night.endedAt == nil {
                // Loudness is saved every minute, so it also covers quiet stretches without events.
                let lastMinute = night.listeningFrom.addingTimeInterval(Double(night.noiseLevels.count) * 60)
                night.endedAt = max(night.events.map(\.end).max() ?? lastMinute, lastMinute)
            }
            await NightAnalyzer.process(night, context: context)
        }
    }
}
