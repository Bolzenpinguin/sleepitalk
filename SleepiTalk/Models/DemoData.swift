#if DEBUG
import Foundation
import SwiftData

/// Creates a fake night to try out the morning screens without sleeping 8 hours.
enum DemoData {
    @MainActor
    @discardableResult
    static func insertNight(into context: ModelContext) -> Night {
        let cal = Calendar.current
        let start = cal.date(bySettingHour: 23, minute: 10, second: 0,
                             of: cal.date(byAdding: .day, value: -1, to: .now)!)!
        let night = Night(startedAt: start, delayMinutes: 15)
        night.endedAt = start.addingTimeInterval(7.5 * 3600)
        context.insert(night)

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
        for (kind, hour, duration, transcript) in samples {
            let e = SoundEvent(kind: kind, start: night.listeningFrom.addingTimeInterval(hour * 3600),
                               duration: duration, confidence: 0.8, clipFileName: nil)
            e.transcript = kind == .talking ? transcript : nil
            context.insert(e)
            night.events.append(e)
        }
        try? context.save()
        Task { await NightAnalyzer.process(night, context: context) }
        return night
    }
}
#endif
