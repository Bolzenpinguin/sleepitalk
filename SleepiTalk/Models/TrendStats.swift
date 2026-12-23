import Foundation

/// One night reduced to the numbers the trends need. No SwiftData, so it is easy to test.
struct NightPoint: Identifiable, Sendable {
    let id: UUID
    let bed: Date
    let wake: Date
    let listened: TimeInterval
    let snoreRatio: Double
    let talkCount: Int
    let coughCount: Int
    let level: Double?
    let mood: Int?
    let factors: Set<Factor>

    /// The calendar day the night belongs to: going to bed at 01:00 still counts as the evening before.
    func day(_ cal: Calendar) -> Date { Self.day(for: bed, cal) }

    static func day(for bed: Date, _ cal: Calendar) -> Date {
        let start = cal.startOfDay(for: bed)
        guard cal.component(.hour, from: bed) < 12 else { return start }
        return cal.date(byAdding: .day, value: -1, to: start)!
    }

    /// Clock minutes since noon of the night's day, so times around midnight can be averaged.
    /// Uses wall-clock time: a daylight saving switch must not look like a shifted night.
    func minutesFromNoon(_ date: Date, _ cal: Calendar) -> Double {
        let days = cal.dateComponents([.day], from: day(cal), to: cal.startOfDay(for: date)).day ?? 0
        let time = cal.dateComponents([.hour, .minute], from: date)
        return Double((days * 24 + (time.hour ?? 0) - 12) * 60 + (time.minute ?? 0))
    }
}

enum TrendRange: String, CaseIterable, Identifiable, Sendable {
    case week, month, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: "Woche"
        case .month: "Monat"
        case .all: "Gesamt"
        }
    }

    private var component: Calendar.Component? {
        switch self {
        case .week: .weekOfYear
        case .month: .month
        case .all: nil
        }
    }

    /// The period `offset` steps away from the one containing `reference`; nil means everything.
    func interval(offset: Int, reference: Date, _ cal: Calendar) -> DateInterval? {
        guard let component,
              let date = cal.date(byAdding: component, value: offset, to: reference) else { return nil }
        return cal.dateInterval(of: component, for: date)
    }
}

struct TrendSummary: Sendable {
    let nights: Int
    let snoreRatio: Double?
    let talkCount: Double?
    let listened: TimeInterval?
    let level: Double?
    let mood: Double?
    /// Average deviation from the usual bed and wake times, in minutes. Needs three nights.
    let irregularity: Double?

    init(_ points: [NightPoint], _ cal: Calendar) {
        nights = points.count
        snoreRatio = Self.mean(points.map(\.snoreRatio))
        talkCount = Self.mean(points.map { Double($0.talkCount) })
        listened = Self.mean(points.map(\.listened))
        level = Self.mean(points.compactMap(\.level))
        mood = Self.mean(points.compactMap { $0.mood.map(Double.init) })
        if points.count >= 3 {
            let bed = Self.meanDeviation(points.map { $0.minutesFromNoon($0.bed, cal) })
            let wake = Self.meanDeviation(points.map { $0.minutesFromNoon($0.wake, cal) })
            irregularity = (bed + wake) / 2
        } else {
            irregularity = nil
        }
    }

    static func mean(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private static func meanDeviation(_ values: [Double]) -> Double {
        let m = mean(values) ?? 0
        return mean(values.map { abs($0 - m) }) ?? 0
    }
}

/// Average nights with a factor compared to nights without it.
struct FactorEffect: Identifiable, Sendable {
    static let minimumNights = 3

    let factor: Factor
    let nightsWith: Int
    let nightsWithout: Int
    let snoreWith: Double
    let snoreWithout: Double
    let talksWith: Double
    let talksWithout: Double

    var id: String { factor.id }

    static func all(in points: [NightPoint]) -> [FactorEffect] {
        Factor.allCases.compactMap { factor in
            let with = points.filter { $0.factors.contains(factor) }
            let without = points.filter { !$0.factors.contains(factor) }
            guard with.count >= minimumNights, without.count >= minimumNights else { return nil }
            func avg(_ p: [NightPoint], _ value: (NightPoint) -> Double) -> Double {
                p.map(value).reduce(0, +) / Double(p.count)
            }
            return FactorEffect(
                factor: factor, nightsWith: with.count, nightsWithout: without.count,
                snoreWith: avg(with) { $0.snoreRatio }, snoreWithout: avg(without) { $0.snoreRatio },
                talksWith: avg(with) { Double($0.talkCount) }, talksWithout: avg(without) { Double($0.talkCount) })
        }
    }
}

enum Trends {
    /// Shorter recordings are tests or naps and would distort the averages.
    static let minimumDuration: TimeInterval = 3600

    /// Drops short recordings and keeps the longest one per day, oldest first.
    static func usable(_ points: [NightPoint], _ cal: Calendar) -> [NightPoint] {
        Dictionary(grouping: points.filter { $0.listened >= minimumDuration }) { $0.day(cal) }
            .compactMap { $0.value.max { $0.listened < $1.listened } }
            .sorted { $0.bed < $1.bed }
    }

    static func points(_ points: [NightPoint], in interval: DateInterval?, _ cal: Calendar) -> [NightPoint] {
        guard let interval else { return points }
        return points.filter { let d = $0.day(cal); return d >= interval.start && d < interval.end }
    }
}
