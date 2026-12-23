import Charts
import SwiftData
import SwiftUI

struct TrendsView: View {
    @Query(sort: \Night.startedAt) private var nights: [Night]
    @State private var range: TrendRange = .week
    @State private var offset = 0
    @State private var usable: [NightPoint] = []

    private let cal = Calendar.current

    var body: some View {
        let interval = range.interval(offset: offset, reference: .now, cal)
        let points = Trends.points(usable, in: interval, cal)
        let now = TrendSummary(points, cal)
        let before = range == .all ? nil : TrendSummary(
            Trends.points(usable, in: range.interval(offset: offset - 1, reference: .now, cal), cal), cal)

        ScrollView {
            VStack(spacing: 16) {
                Picker("Zeitraum", selection: $range) {
                    ForEach(TrendRange.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                if let interval { periodBar(interval) }

                if points.isEmpty {
                    ContentUnavailableView("Keine Nächte", systemImage: "chart.bar.xaxis",
                                           description: Text("Hier erscheinen Aufnahmen ab einer Stunde Länge."))
                        .padding(.top, 40)
                } else {
                    tiles(now, before)
                    charts(points, interval)
                    regularity(points, now, interval)
                }
                factorCard
            }
            .padding()
        }
        .background(StarryBackground())
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle("Trends")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: range) { offset = 0 }
        .onAppear { usable = Trends.usable(nights.filter { $0.endedAt != nil }.map(\.point), cal) }
    }

    private func periodBar(_ interval: DateInterval) -> some View {
        HStack {
            Button("Früher", systemImage: "chevron.left") { offset -= 1 }
            Spacer()
            Text(range == .week
                 ? "\(interval.start.formatted(.dateTime.day().month(.abbreviated))) – \(interval.end.addingTimeInterval(-1).formatted(.dateTime.day().month(.abbreviated).year()))"
                 : interval.start.formatted(.dateTime.month(.wide).year()))
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button("Später", systemImage: "chevron.right") { offset += 1 }
                .disabled(offset >= 0)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
    }

    // MARK: - Tiles

    private func tiles(_ now: TrendSummary, _ before: TrendSummary?) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            tile("Ø Schnarchanteil", now.snoreRatio, before?.snoreRatio, lowerIsBetter: true) { Fmt.percent($0) }
            tile("Ø Reden pro Nacht", now.talkCount, before?.talkCount, lowerIsBetter: nil) {
                $0.formatted(.number.precision(.fractionLength(1))) + "×"
            }
            tile("Ø Aufnahmedauer", now.listened, before?.listened, lowerIsBetter: nil) { Fmt.duration($0) }
            tile("Ø Stimmung", now.mood, before?.mood, lowerIsBetter: false) {
                $0.formatted(.number.precision(.fractionLength(1))) + " / 5"
            }
        }
    }

    private func tile(_ title: String, _ value: Double?, _ before: Double?, lowerIsBetter: Bool?,
                      format: (Double) -> String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(Theme.secondaryText)
            Text(value.map(format) ?? "–").font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            if let value, let before {
                // Compare what is shown, so equal numbers never get an arrow.
                let same = format(value) == format(before)
                let up = value > before
                Label("vorher \(format(before))", systemImage: same ? "equal" : up ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption2)
                    .foregroundStyle(same || lowerIsBetter == nil ? Theme.secondaryText
                                     : up == lowerIsBetter! ? .orange : .green)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .themeCard(radius: 20)
    }

    // MARK: - Charts

    @ViewBuilder
    private func charts(_ points: [NightPoint], _ interval: DateInterval?) -> some View {
        barCard("Schnarchanteil", points, interval, color: EventKind.snoring.color, unit: " %") { $0.snoreRatio * 100 }
        barCard("Reden pro Nacht", points, interval, color: EventKind.talking.color, unit: "×") { Double($0.talkCount) }
        barCard("Aufnahmedauer", points, interval, color: Theme.accent, unit: " h") { $0.listened / 3600 }
        if points.contains(where: { $0.level != nil }) {
            barCard("Geräuschpegel (0–100, nicht geeicht)", points.filter { $0.level != nil }, interval,
                    color: EventKind.coughing.color, unit: "") { $0.level ?? 0 }
        }
    }

    private func barCard(_ title: String, _ points: [NightPoint], _ interval: DateInterval?, color: Color,
                         unit: String, value: @escaping (NightPoint) -> Double) -> some View {
        card(title) {
            Chart(points) { p in
                BarMark(x: .value("Nacht", p.day(cal), unit: .day), y: .value(title, value(p)))
                    .foregroundStyle(color.gradient)
                    .cornerRadius(4)
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                    AxisGridLine()
                    AxisValueLabel { Text("\((v.as(Double.self) ?? 0).formatted())\(unit)") }
                }
            }
            .modifier(DayAxis(domain: domain(points, interval), range: range))
            .frame(height: 160)
        }
    }

    private func regularity(_ points: [NightPoint], _ now: TrendSummary, _ interval: DateInterval?) -> some View {
        card("Regelmäßigkeit") {
            Text(now.irregularity.map { "Start und Ende weichen im Schnitt \(Int($0.rounded())) Min. von deiner üblichen Zeit ab." }
                 ?? "Ab drei Nächten siehst du hier, wie regelmäßig deine Zeiten sind.")
                .font(.footnote).foregroundStyle(Theme.secondaryText)
            Chart(points) { p in
                // Negated so the evening is at the top and the morning below.
                BarMark(x: .value("Nacht", p.day(cal), unit: .day),
                        yStart: .value("Start", -p.minutesFromNoon(p.bed, cal)),
                        yEnd: .value("Ende", -p.minutesFromNoon(p.wake, cal)))
                    .foregroundStyle(Theme.accent.opacity(0.7))
                    .cornerRadius(6)
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis {
                AxisMarks(position: .leading, values: .stride(by: 120)) { v in
                    AxisGridLine()
                    AxisValueLabel { Text(clock(-(v.as(Double.self) ?? 0))) }
                }
            }
            .modifier(DayAxis(domain: domain(points, interval), range: range))
            .frame(height: 200)
        }
    }

    private func clock(_ minutesFromNoon: Double) -> String {
        let m = (Int(minutesFromNoon) + 720) % 1440
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    private func domain(_ points: [NightPoint], _ interval: DateInterval?) -> ClosedRange<Date> {
        if let interval { return interval.start...interval.end }
        let days = points.map { $0.day(cal) }
        let first = days.min() ?? .now, last = days.max() ?? .now
        return first...cal.date(byAdding: .day, value: 1, to: last)!
    }

    // MARK: - Factors

    private var factorCard: some View {
        let effects = FactorEffect.all(in: usable)
        return card("Was hängt mit deinen Nächten zusammen?") {
            if effects.isEmpty {
                Text("Markiere abends oder morgens Faktoren. Der Vergleich erscheint ab \(FactorEffect.minimumNights) Nächten mit und \(FactorEffect.minimumNights) ohne einen Faktor.")
                    .font(.footnote).foregroundStyle(Theme.secondaryText)
            } else {
                Text("Alle Nächte, jeweils mit und ohne Faktor").font(.caption).foregroundStyle(Theme.secondaryText)
                ForEach(effects) { e in
                    VStack(alignment: .leading, spacing: 6) {
                        Label(e.factor.title, systemImage: e.factor.symbol).font(.headline)
                        effectRow("Mit (\(e.nightsWith))", e.snoreWith, e.talksWith)
                        effectRow("Ohne (\(e.nightsWithout))", e.snoreWithout, e.talksWithout)
                    }
                    .padding(.vertical, 4)
                }
                Text("Das zeigt einen Zusammenhang, keine Ursache.")
                    .font(.caption).foregroundStyle(Theme.secondaryText)
            }
        }
    }

    private func effectRow(_ title: String, _ snore: Double, _ talks: Double) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.secondaryText)
            Spacer()
            Label(Fmt.percent(snore), systemImage: EventKind.snoring.symbol).foregroundStyle(EventKind.snoring.color)
            Label(talks.formatted(.number.precision(.fractionLength(1))) + "×", systemImage: EventKind.talking.symbol)
                .foregroundStyle(EventKind.talking.color)
                .frame(width: 84, alignment: .trailing)
        }
        .font(.subheadline.monospacedDigit())
    }

    private func card<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            content()
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }
}

private struct DayAxis: ViewModifier {
    let domain: ClosedRange<Date>
    let range: TrendRange

    func body(content: Content) -> some View {
        content
            .chartXScale(domain: domain)
            .chartXAxis {
                if range == .week {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                    }
                } else {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                }
            }
    }
}
