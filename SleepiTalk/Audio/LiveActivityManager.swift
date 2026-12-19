import ActivityKit
import Foundation

/// Shows the running recording as a Live Activity (Lock Screen + Dynamic Island).
@MainActor
final class LiveActivityManager {
    private var activity: Activity<SleepActivityAttributes>?
    private var state: SleepActivityAttributes.ContentState?
    private var switchTask: Task<Void, Never>?

    func start(night: Night) {
        endStaleActivities()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = SleepActivityAttributes.ContentState(
            listenFrom: night.listeningFrom,
            isListening: night.listeningFrom <= .now
        )
        do {
            activity = try Activity.request(
                attributes: SleepActivityAttributes(startedAt: night.startedAt),
                content: .init(state: state, staleDate: nil),
                pushType: nil
            )
            self.state = state
        } catch {
            print("Live Activity failed: \(error)")
        }

        // Flip from "Aufnahme in …" to "Höre zu" when the delay is over.
        if !state.isListening {
            let wait = night.listeningFrom.timeIntervalSinceNow
            switchTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.mutate { $0.isListening = true }
            }
        }
    }

    func update(night: Night) {
        mutate {
            $0.talking = night.events(of: .talking).count
            $0.snoring = night.events(of: .snoring).count
            $0.coughing = night.events(of: .coughing).count
            $0.isListening = night.listeningFrom <= .now
        }
    }

    func markProcessing() {
        switchTask?.cancel()
        mutate { $0.isProcessing = true; $0.isListening = true }
    }

    func end() {
        switchTask?.cancel()
        guard let activity, let state else { return }
        Task { await activity.end(.init(state: state, staleDate: nil), dismissalPolicy: .immediate) }
        self.activity = nil
        self.state = nil
    }

    /// Activities left over from a crashed / killed session.
    func endStaleActivities() {
        for a in Activity<SleepActivityAttributes>.activities where a.id != activity?.id {
            Task { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    private func mutate(_ change: (inout SleepActivityAttributes.ContentState) -> Void) {
        guard let activity, var s = state else { return }
        change(&s)
        guard s != state else { return }
        state = s
        Task { await activity.update(.init(state: s, staleDate: nil)) }
    }
}
