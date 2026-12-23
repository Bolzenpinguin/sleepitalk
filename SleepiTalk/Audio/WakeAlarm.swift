import AlarmKit
import Foundation
import SwiftUI

/// One wake-up alarm per recording, rung by the system. It also works in silent mode
/// and if the app gets terminated during the night.
@MainActor
enum WakeAlarm {
    static let snoozeMinutes = 9
    private static let idKey = "wakeAlarmID"

    static func requestPermission() async -> Bool {
        (try? await AlarmManager.shared.requestAuthorization()) == .authorized
    }

    /// Next time the clock shows `minutes` (since midnight).
    static func nextDate(minutes: Int, after now: Date = .now, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(after: now, matching: DateComponents(hour: minutes / 60, minute: minutes % 60, second: 0),
                          matchingPolicy: .nextTime)
    }

    static func schedule(at date: Date) async throws {
        cancel()
        let snooze = AlarmButton(text: "Schlummern", textColor: .white, systemImageName: "zzz")
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = .init(title: "Guten Morgen!", secondaryButton: snooze, secondaryButtonBehavior: .countdown)
        } else {
            alert = .init(title: "Guten Morgen!",
                          stopButton: AlarmButton(text: "Aufstehen", textColor: .white, systemImageName: "sun.horizon.fill"),
                          secondaryButton: snooze, secondaryButtonBehavior: .countdown)
        }
        let attributes = AlarmAttributes<WakeAlarmMetadata>(
            presentation: .init(alert: alert, countdown: .init(title: "Schlummern")),
            tintColor: Palette.accentFill)
        let id = UUID()
        _ = try await AlarmManager.shared.schedule(id: id, configuration: .init(
            countdownDuration: .init(preAlert: nil, postAlert: TimeInterval(snoozeMinutes * 60)),
            schedule: .fixed(date),
            attributes: attributes,
            stopIntent: StopRecordingIntent()))
        UserDefaults.standard.set(id.uuidString, forKey: idKey)
    }

    /// Returns true once the alarm rang and was switched off (not snoozed), false if it was cancelled before.
    /// The stop intent alone is not enough: the system does not reliably run it while the app is in the background.
    static func wasSwitchedOff(ringingAt date: Date) async -> Bool {
        guard let id = UserDefaults.standard.string(forKey: idKey).flatMap(UUID.init) else { return false }
        for await alarms in AlarmManager.shared.alarmUpdates where !alarms.contains(where: { $0.id == id }) {
            return !Task.isCancelled && Date.now >= date
        }
        return false
    }

    static func cancel() {
        guard let id = UserDefaults.standard.string(forKey: idKey).flatMap(UUID.init) else { return }
        try? AlarmManager.shared.cancel(id: id)
        UserDefaults.standard.removeObject(forKey: idKey)
    }
}
