import ActivityKit
import AppIntents
import SwiftUI

/// Shared between the app and the widget extension.
struct SleepActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var listenFrom: Date
        var isListening: Bool
        var isProcessing: Bool = false
        var talking: Int = 0
        var snoring: Int = 0
        var coughing: Int = 0
    }

    var startedAt: Date
}

/// "Beenden" button inside the Live Activity. Runs in the app process.
struct StopRecordingIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Aufnahme beenden"
    static var description = IntentDescription("Beendet die Schlafaufnahme und wertet die Nacht aus.")
    static var openAppWhenRun: Bool = true

    /// Set by the app at launch; nil inside the widget extension.
    @MainActor static var handler: (@MainActor () async -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.handler?()
        return .result()
    }
}
