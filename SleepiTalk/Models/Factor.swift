import Foundation

/// Things that may influence a night. Raw values are stored, so never rename them.
enum Factor: String, CaseIterable, Identifiable, Sendable {
    case coffee, alcohol, lateMeal, stress, sport, screen, medication, blockedNose

    var id: String { rawValue }

    var title: String {
        switch self {
        case .coffee: "Kaffee"
        case .alcohol: "Alkohol"
        case .lateMeal: "Spät gegessen"
        case .stress: "Stress"
        case .sport: "Sport"
        case .screen: "Lange am Bildschirm"
        case .medication: "Medikamente"
        case .blockedNose: "Nase zu"
        }
    }

    var symbol: String {
        switch self {
        case .coffee: "cup.and.saucer.fill"
        case .alcohol: "wineglass.fill"
        case .lateMeal: "fork.knife"
        case .stress: "bolt.heart.fill"
        case .sport: "figure.run"
        case .screen: "iphone"
        case .medication: "pills.fill"
        case .blockedNose: "nose.fill"
        }
    }
}

/// How the user felt after waking up, 1 (awful) ... 5 (great).
enum Mood: Int, CaseIterable, Identifiable, Sendable {
    case awful = 1, tired, okay, good, great

    var id: Int { rawValue }

    var emoji: String {
        switch self {
        case .awful: "😫"
        case .tired: "🥱"
        case .okay: "😐"
        case .good: "🙂"
        case .great: "🤩"
        }
    }

    var title: String {
        switch self {
        case .awful: "Gerädert"
        case .tired: "Müde"
        case .okay: "Geht so"
        case .good: "Gut"
        case .great: "Topfit"
        }
    }
}
