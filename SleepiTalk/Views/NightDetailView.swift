import Charts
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
                    JournalCard(night: night)
                    statTiles
                    timelineCard(proxy: proxy)
                    if night.noiseLevels.contains(where: { $0 != Night.missingLevel }) { levelCard }
                    filterChips
                    LazyVStack(spacing: 10) {
                        if events.isEmpty {
                            Text("Keine Ereignisse").foregroundStyle(Palette.textMuted).padding()
                        }
                        ForEach(events) { event in
                            EventRow(event: event,
                                     isPlaying: player.isPlaying(event),
                                     progress: player.isPlaying(event) ? player.progress : 0,
                                     onPlay: { player.toggle(event) },
                                     onDeleteClip: { deleteClip(event) },
                                     onRemove: { remove(event) })
                            .id(event.persistentModelID)
                        }
                    }
                }
                .padding()
            }
        }
        .screenBackground()
        .navigationTitle(night.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Neu auswerten", systemImage: "arrow.clockwise") { reanalyze() }
            .disabled(reanalyzing || night.endedAt == nil)
        }
        .onDisappear {
            player.stop()
            try? context.save()
        }
    }

    private func reanalyze() {
        guard !reanalyzing else { return }
        Task {
            reanalyzing = true
            await NightAnalyzer.process(night, context: context)
            reanalyzing = false
        }
    }

    private func deleteClip(_ event: SoundEvent) {
        if player.isPlaying(event) { player.stop() }
        withAnimation { ClipStorage.deleteClip(event) }
        try? context.save()
    }

    /// Removes a wrongly detected event completely, so statistics and summary stay right.
    private func remove(_ event: SoundEvent) {
        if player.isPlaying(event) { player.stop() }
        ClipStorage.deleteClip(event)
        withAnimation {
            night.events.removeAll { $0 === event }
            context.delete(event)
        }
        try? context.save()
        reanalyze()
    }

    private var levelCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Geräuschpegel")
            Chart(levelPoints, id: \.date) { p in
                AreaMark(x: .value("Zeit", p.date), y: .value("Pegel", p.value),
                         series: .value("Abschnitt", p.segment), stacking: .unstacked)
                    .foregroundStyle(Palette.accent)
            }
            .chartYScale(domain: 0...100)
            .chartXScale(domain: night.listeningFrom...max(night.effectiveEnd, night.listeningFrom.addingTimeInterval(60)))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().minute())
                }
            }
            .frame(height: 120)
            Text("Skala 0–100, Durchschnitt pro Minute. Das Mikrofon ist nicht geeicht, die Werte sind keine Dezibel.")
                .font(.caption2).foregroundStyle(Palette.textMuted)
        }
        .padding()
        .card()
    }

    /// A new segment starts after every gap, so interruptions stay visible.
    private var levelPoints: [(date: Date, value: Double, segment: Int)] {
        var segment = 0
        return night.noiseLevels.enumerated().compactMap { minute, db in
            guard db != Night.missingLevel else { segment += 1; return nil }
            return (night.listeningFrom.addingTimeInterval(Double(minute) * 60), Fmt.loudness(db), segment)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(Fmt.time(night.listeningFrom)) – \(night.endedAt.map(Fmt.time) ?? "…")")
                .font(.serif(.largeTitle))
            Text("\(Fmt.duration(night.listenedDuration)) aufgezeichnet"
                 + (night.delayMinutes > 0 ? " · \(night.delayMinutes) min Einschlafzeit" : ""))
                .foregroundStyle(Palette.textMuted)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(night.summaryByAI ? "Apple Intelligence" : "Zusammenfassung",
                      systemImage: night.summaryByAI ? "apple.intelligence" : "text.alignleft")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(night.summaryByAI ? Palette.accent : Palette.textMuted)
                Spacer()
                if reanalyzing { ProgressView() }
            }
            Text(night.summary ?? "Noch nicht ausgewertet.")
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var statTiles: some View {
        HStack(spacing: 10) {
            StatTile(kind: .talking, value: "\(night.events(of: .talking).count)", unit: "×")
            StatTile(kind: .snoring,
                     value: Fmt.percent(night.snoreRatio), unit: "",
                     detail: Fmt.duration(night.snoreDuration))
            StatTile(kind: .coughing, value: "\(night.events(of: .coughing).count)", unit: "×")
        }
    }

    private func timelineCard(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Verlauf der Nacht")
            NightTimeline(start: night.listeningFrom, end: night.effectiveEnd,
                          events: night.sortedEvents, activeID: player.playingID) { event in
                filter = nil
                withAnimation { proxy.scrollTo(event.persistentModelID, anchor: .center) }
                player.play(event)
            }
        }
        .padding()
        .card()
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                chip(nil, title: "Alle", color: Palette.accent)
                ForEach(EventKind.allCases) { chip($0, title: $0.title, color: $0.color) }
            }
        }
    }

    private func chip(_ kind: EventKind?, title: String, color: Color) -> some View {
        Chip(title: title, selected: filter == kind, color: color) { withAnimation { filter = kind } }
    }
}

struct StatTile: View {
    let kind: EventKind
    let value: String
    let unit: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: kind.symbol).foregroundStyle(kind.color)
            Text(value + unit).font(.serif(.title2)).minimumScaleFactor(0.6).lineLimit(1)
            Text(kind.title).font(.caption).foregroundStyle(Palette.textMuted)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let detail { Text(detail).font(.caption2).foregroundStyle(Palette.textMuted) }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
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
                        Capsule().fill(Palette.surfaceRaised)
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
            .foregroundStyle(Palette.textMuted)
        }
    }
}

struct EventRow: View {
    let event: SoundEvent
    let isPlaying: Bool
    let progress: Double
    let onPlay: () -> Void
    let onDeleteClip: () -> Void
    let onRemove: () -> Void
    @State private var confirmRemove = false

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
                        .font(.subheadline).foregroundStyle(Palette.textMuted)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                if let t = event.transcript {
                    Text(t.isEmpty ? "(nicht verständlich)" : "„\(t)“")
                        .font(.serif(.callout, .regular)).italic()
                        .foregroundStyle(t.isEmpty ? Palette.textMuted : Palette.text)
                }
            }
            Spacer(minLength: 0)

            if event.clipURL != nil {
                ZStack {
                    Circle().stroke(Palette.border, lineWidth: 3)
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
                    .foregroundStyle(Palette.textMuted)
            }

            Menu {
                if let url = event.clipURL {
                    ShareLink(item: url, preview: SharePreview("\(event.kind.title) um \(Fmt.time(event.start))")) {
                        Label("Teilen", systemImage: "square.and.arrow.up")
                    }
                    Button("Aufnahme löschen", systemImage: "waveform.slash", role: .destructive, action: onDeleteClip)
                }
                Button("Falsch erkannt – entfernen", systemImage: "trash", role: .destructive) { confirmRemove = true }
            } label: {
                Image(systemName: "ellipsis").frame(width: 32, height: 40).contentShape(Rectangle())
            }
            .accessibilityLabel("Mehr")
        }
        .confirmationDialog("Ereignis entfernen?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Entfernen", role: .destructive, action: onRemove)
        } message: {
            Text("Es zählt dann nicht mehr in der Auswertung.")
        }
        .padding(12)
        .card(highlight: isPlaying ? event.kind.color : nil)
        .contentShape(RoundedRectangle(cornerRadius: 20))
        .onTapGesture { if event.clipURL != nil { onPlay() } }
        .accessibilityAddTraits(.isButton)
    }
}
