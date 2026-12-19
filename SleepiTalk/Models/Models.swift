import Foundation
import SwiftData
import SwiftUI

enum EventKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case talking, snoring, coughing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .talking: "Reden"
        case .snoring: "Schnarchen"
        case .coughing: "Husten"
        }
    }

    var symbol: String {
        switch self {
        case .talking: "bubble.left.and.text.bubble.right.fill"
        case .snoring: "zzz"
        case .coughing: "lungs.fill"
        }
    }

    var color: Color {
        switch self {
        case .talking: Color(red: 0.35, green: 0.80, blue: 1.0)
        case .snoring: Color(red: 0.62, green: 0.56, blue: 1.0)
        case .coughing: Color(red: 1.0, green: 0.72, blue: 0.36)
        }
    }

    /// Minimum classifier confidence before something counts (before sensitivity offset).
    var baseThreshold: Double {
        switch self {
        case .talking: 0.6
        case .snoring: 0.5
        case .coughing: 0.5
        }
    }

    /// Silence gap after which an ongoing event is considered finished.
    var mergeGap: TimeInterval {
        switch self {
        case .talking: 3
        case .snoring: 20
        case .coughing: 4
        }
    }

    /// Maximum audio stored per clip (the event itself can last longer).
    var maxClipSeconds: Double {
        switch self {
        case .talking: 120
        case .snoring: 30
        case .coughing: 20
        }
    }
}

enum Sensitivity: String, CaseIterable, Identifiable, Sendable {
    case low, medium, high
    var id: String { rawValue }
    var title: String {
        switch self {
        case .low: "Niedrig"
        case .medium: "Mittel"
        case .high: "Hoch"
        }
    }
    var thresholdOffset: Double {
        switch self {
        case .low: 0.15
        case .medium: 0
        case .high: -0.2
        }
    }
}

@Model
final class Night {
    var id: UUID
    var startedAt: Date
    var delayMinutes: Int
    var listeningFrom: Date
    var endedAt: Date?
    var summary: String?
    var summaryByAI: Bool = false
    var isProcessed: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \SoundEvent.night)
    var events: [SoundEvent] = []

    init(startedAt: Date, delayMinutes: Int) {
        self.id = UUID()
        self.startedAt = startedAt
        self.delayMinutes = delayMinutes
        self.listeningFrom = startedAt.addingTimeInterval(TimeInterval(delayMinutes * 60))
    }

    var effectiveEnd: Date { endedAt ?? .now }
    var listenedDuration: TimeInterval { max(0, effectiveEnd.timeIntervalSince(listeningFrom)) }

    func events(of kind: EventKind) -> [SoundEvent] { events.filter { $0.kind == kind } }
    var sortedEvents: [SoundEvent] { events.sorted { $0.start < $1.start } }

    var title: String {
        let cal = Calendar.current
        let next = cal.date(byAdding: .day, value: 1, to: startedAt) ?? startedAt
        let d1 = startedAt.formatted(.dateTime.day().month(.abbreviated))
        let d2 = next.formatted(.dateTime.day().month(.abbreviated))
        return "\(d1) → \(d2)"
    }
}

@Model
final class SoundEvent {
    var kindRaw: String
    var start: Date
    var duration: Double
    var confidence: Double
    var clipFileName: String?
    var transcript: String?
    var night: Night?

    init(kind: EventKind, start: Date, duration: Double, confidence: Double, clipFileName: String?) {
        self.kindRaw = kind.rawValue
        self.start = start
        self.duration = duration
        self.confidence = confidence
        self.clipFileName = clipFileName
    }

    var kind: EventKind { EventKind(rawValue: kindRaw) ?? .talking }
    var end: Date { start.addingTimeInterval(duration) }

    var clipURL: URL? {
        guard let clipFileName, let nightID = night?.id else { return nil }
        let url = ClipStorage.folder(for: nightID).appending(path: clipFileName)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
}

enum ClipStorage {
    static var root: URL {
        URL.documentsDirectory.appending(path: "Clips", directoryHint: .isDirectory)
    }

    static func folder(for nightID: UUID) -> URL {
        let url = root.appending(path: nightID.uuidString, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func deleteFolder(for nightID: UUID) {
        try? FileManager.default.removeItem(at: root.appending(path: nightID.uuidString))
    }
}

enum Fmt {
    static func duration(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s) s" }
        let m = s / 60
        if m < 60 { return "\(m) min" }
        return "\(m / 60) h \(m % 60) min"
    }

    static func time(_ date: Date) -> String {
        date.formatted(.dateTime.hour().minute())
    }
}
