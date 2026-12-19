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

enum LivePalette {
    static let accent = Color(red: 0.18, green: 0.83, blue: 0.81)
    static let background = Color(red: 0.04, green: 0.09, blue: 0.17)
    static let secondary = Color(red: 0.56, green: 0.70, blue: 0.85)
    static let talking = Color(red: 0.35, green: 0.80, blue: 1.0)
    static let snoring = Color(red: 0.62, green: 0.56, blue: 1.0)
    static let coughing = Color(red: 1.0, green: 0.72, blue: 0.36)
}
