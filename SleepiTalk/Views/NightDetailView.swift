import SwiftData
import SwiftUI

struct NightDetailView: View {
    let night: Night
    @Environment(\.modelContext) private var context
    @State private var player = ClipPlayer()
    @State private var filter: EventKind?
    @State private var reanalyzing = false

    private var events: [SoundEvent] {
        night.sortedEvents.filter { filter == nil || $0.kind == filter }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    summaryCard
                    statTiles
                    timelineCard(proxy: proxy)
                    filterChips
                    LazyVStack(spacing: 10) {
                        if events.isEmpty {
                            Text("Keine Ereignisse").foregroundStyle(.secondary).padding()
                        }
                        ForEach(events) { event in
                            EventRow(event: event,
                                     isPlaying: player.isPlaying(event),
                                     progress: player.isPlaying(event) ? player.progress : 0) {
                                player.toggle(event)
                            }
                            .id(event.persistentModelID)
                        }
                    }
                }
                .padding()
            }
        }
        .background(StarryBackground())
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationTitle(night.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Neu auswerten", systemImage: "arrow.clockwise") {
                Task {
                    reanalyzing = true
                    await NightAnalyzer.process(night, context: context)
                    reanalyzing = false
                }
            }
            .disabled(reanalyzing || night.endedAt == nil)
        }
        .onDisappear { player.stop() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(Fmt.time(night.listeningFrom)) – \(night.endedAt.map(Fmt.time) ?? "…")")
                .font(.largeTitle.bold())
            Text("\(Fmt.duration(night.listenedDuration)) aufgezeichnet"
                 + (night.delayMinutes > 0 ? " · \(night.delayMinutes) min Einschlafzeit" : ""))
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(night.summaryByAI ? "Apple Intelligence" : "Zusammenfassung",
                      systemImage: night.summaryByAI ? "apple.intelligence" : "text.alignleft")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(night.summaryByAI ? AnyShapeStyle(.linearGradient(
                        colors: [.orange, .pink, .purple, .cyan], startPoint: .leading, endPoint: .trailing))
                        : AnyShapeStyle(Theme.accent))
                Spacer()
                if reanalyzing { ProgressView() }
            }
            Text(night.summary ?? "Noch nicht ausgewertet.")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard()
    }

    private var statTiles: some View {
        HStack(spacing: 10) {
            StatTile(kind: .talking, value: "\(night.events(of: .talking).count)", unit: "×")
            StatTile(kind: .snoring,
                     value: Fmt.duration(night.events(of: .snoring).reduce(0) { $0 + $1.duration }),
                     unit: "")
            StatTile(kind: .coughing, value: "\(night.events(of: .coughing).count)", unit: "×")
        }
    }

    private func timelineCard(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Verlauf der Nacht").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)
            NightTimeline(start: night.listeningFrom, end: night.effectiveEnd,
                          events: night.sortedEvents, activeID: player.playingID) { event in
                filter = nil
                withAnimation { proxy.scrollTo(event.persistentModelID, anchor: .center) }
                player.play(event)
            }
        }
        .padding()
        .themeCard()
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                chip(nil, title: "Alle", color: Theme.accent)
                ForEach(EventKind.allCases) { chip($0, title: $0.title, color: $0.color) }
            }
        }
    }

    private func chip(_ kind: EventKind?, title: String, color: Color) -> some View {
        let selected = filter == kind
        return Button(title) { withAnimation { filter = kind } }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(selected ? color.opacity(0.18) : Theme.card.opacity(0.85), in: Capsule())
            .overlay(Capsule().stroke(selected ? color : Theme.cardStroke, lineWidth: 1))
            .foregroundStyle(selected ? color : .primary)
    }
}

struct StatTile: View {
    let kind: EventKind
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: kind.symbol).foregroundStyle(kind.color)
            Text(value + unit).font(.title2.bold()).minimumScaleFactor(0.6).lineLimit(1)
            Text(kind.title).font(.caption).foregroundStyle(Theme.secondaryText)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .themeCard(radius: 20)
    }
}

struct NightTimeline: View {
    let start: Date
    let end: Date
    let events: [SoundEvent]
    let activeID: PersistentIdentifier?
    let onTap: (SoundEvent) -> Void

    private let lanes: [EventKind] = [.talking, .coughing, .snoring]
    private let laneHeight: CGFloat = 18

    var body: some View {
        VStack(spacing: 6) {
            GeometryReader { geo in
                let total = max(end.timeIntervalSince(start), 60)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(lanes.enumerated()), id: \.offset) { i, _ in
                        Capsule().fill(.white.opacity(0.06))
                            .frame(height: 4)
                            .offset(y: CGFloat(i) * laneHeight + laneHeight / 2 - 2)
                    }
                    ForEach(events) { event in
                        let lane = CGFloat(lanes.firstIndex(of: event.kind) ?? 0)
                        let x = geo.size.width * CGFloat(event.start.timeIntervalSince(start) / total)
                        let w = max(4, geo.size.width * CGFloat(event.duration / total))
                        let active = activeID == event.persistentModelID
                        RoundedRectangle(cornerRadius: 3)
                            .fill(event.kind.color.opacity(active ? 1 : 0.8))
                            .frame(width: w, height: active ? laneHeight - 2 : laneHeight - 6)
                            .frame(width: max(w, 14), height: laneHeight)
                            .contentShape(Rectangle())
                            .offset(x: min(max(0, x - (max(w, 14) - w) / 2), geo.size.width - max(w, 14)),
                                    y: CGFloat(lane) * laneHeight)
                            .onTapGesture { onTap(event) }
                    }
                }
            }
            .frame(height: laneHeight * CGFloat(lanes.count))

            HStack {
                Text(Fmt.time(start))
                Spacer()
                Text(Fmt.time(start.addingTimeInterval(end.timeIntervalSince(start) / 2)))
                Spacer()
                Text(Fmt.time(end))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
        }
    }
}

struct EventRow: View {
    let event: SoundEvent
    let isPlaying: Bool
    let progress: Double
    let onPlay: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: event.kind.symbol)
                .font(.headline)
                .foregroundStyle(event.kind.color)
                .frame(width: 40, height: 40)
                .background(event.kind.color.opacity(0.15), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(Fmt.time(event.start)).font(.headline.monospacedDigit())
                    Text("\(event.kind.title) · \(Fmt.duration(event.duration))")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                if let t = event.transcript {
                    Text(t.isEmpty ? "(nicht verständlich)" : "„\(t)“")
                        .font(.callout.italic())
                        .foregroundStyle(t.isEmpty ? .secondary : .primary)
                }
            }
            Spacer(minLength: 0)

            if event.clipURL != nil {
                ZStack {
                    Circle().stroke(.white.opacity(0.15), lineWidth: 3)
                    Circle().trim(from: 0, to: progress)
                        .stroke(event.kind.color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Image(systemName: isPlaying ? "stop.fill" : "play.fill")
                        .font(.subheadline)
                }
                .frame(width: 40, height: 40)
            } else {
                Text("kein Audio")
                    .font(.caption2)
                    .foregroundStyle(Theme.secondaryText.opacity(0.7))
            }
        }
        .padding(12)
        .background(Theme.card.opacity(0.85), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .stroke(isPlaying ? event.kind.color : Theme.cardStroke, lineWidth: isPlaying ? 1.5 : 1))
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { if event.clipURL != nil { onPlay() } }
        .accessibilityAddTraits(.isButton)
    }
}
