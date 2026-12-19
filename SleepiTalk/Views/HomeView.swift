import SwiftData
import SwiftUI

enum Route: Hashable {
    case history
    case night(Night)
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(RecordingController.self) private var recorder
    @Query(sort: \Night.startedAt, order: .reverse) private var nights: [Night]

    @AppStorage("delayMinutes") private var delayMinutes = 15
    @AppStorage("sensitivity") private var sensitivityRaw = Sensitivity.medium.rawValue
    @State private var path: [Route] = []

    private let presets = [0, 15, 30, 45, 60]
    private var sensitivity: Sensitivity { Sensitivity(rawValue: sensitivityRaw) ?? .medium }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 22) {
                    presetCards
                    infoPills
                    DelayDial(minutes: $delayMinutes, onStart: start)
                        .padding(.horizontal, 8)
                    bottomPills
                    Text("iPhone ans Ladegerät, Mikrofon Richtung Bett – der Bildschirm darf sich sperren.")
                        .font(.footnote)
                        .foregroundStyle(Theme.secondaryText.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(StarryBackground())
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) { Wordmark() }
                ToolbarItem(placement: .topBarLeading) {
                    Button("Verlauf", systemImage: "line.3.horizontal") { path.append(.history) }
                }
                #if DEBUG
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Demo", systemImage: "wand.and.stars") {
                        path.append(.night(DemoData.insertNight(into: context)))
                    }
                }
                #endif
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .history: HistoryView { path.append(.night($0)) }
                case .night(let night): NightDetailView(night: night)
                }
            }
        }
        .tint(Theme.accent)
        .fullScreenCover(isPresented: .constant(recorder.phase != .idle)) {
            RecordingView()
        }
        .onChange(of: recorder.finishedNight) { _, night in
            guard let night else { return }
            path = [.night(night)]
            recorder.finishedNight = nil
        }
        .alert("Hinweis", isPresented: Binding(
            get: { recorder.errorMessage != nil },
            set: { if !$0 { recorder.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(recorder.errorMessage ?? "")
        }
        .task {
            StopRecordingIntent.handler = { [recorder] in await recorder.stop() }
            await recorder.recoverUnfinished(nights, context: context)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-demoNight") {
                path = [.night(DemoData.insertNight(into: context))]
            }
            if ProcessInfo.processInfo.arguments.contains("-autoStart") { start() }
            #endif
        }
    }

    // MARK: - Sections

    private var presetCards: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Aufnahmeverzögerung", systemImage: "timer")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(presets, id: \.self) { m in
                        let selected = delayMinutes == m
                        Button {
                            withAnimation(.snappy) { delayMinutes = m }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Image(systemName: m == 0 ? "bolt.fill" : "moon.zzz.fill")
                                    .font(.title3)
                                    .foregroundStyle(selected ? Theme.accent : Theme.secondaryText)
                                Text(m == 0 ? "Sofort" : "\(m) Min.")
                                    .font(.system(.title3, design: .rounded, weight: .semibold))
                                    .foregroundStyle(.white)
                            }
                            .padding(14)
                            .frame(width: 104, height: 88, alignment: .leading)
                            .themeCard(radius: 20, highlighted: selected)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.top, 8)
    }

    private var infoPills: some View {
        HStack(spacing: 12) {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                PillLabel(icon: "bed.double.fill",
                          caption: "Jetzt \(Fmt.time(ctx.date))",
                          value: "ab \(Fmt.time(ctx.date.addingTimeInterval(Double(delayMinutes) * 60)))")
            }
            .pill()

            Button {
                let all = Sensitivity.allCases
                let next = all[(all.firstIndex(of: sensitivity)! + 1) % all.count]
                sensitivityRaw = next.rawValue
            } label: {
                PillLabel(icon: "ear.fill", caption: "Empfindlichkeit", value: sensitivity.title)
                    .pill()
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: sensitivityRaw)
        }
    }

    private var bottomPills: some View {
        HStack(spacing: 12) {
            Button { path.append(.history) } label: {
                PillLabel(icon: "moon.stars.fill", caption: "Verlauf",
                          value: nights.count == 1 ? "1 Nacht" : "\(nights.count) Nächte")
                    .pill()
            }
            .buttonStyle(.plain)

            Button {
                if let last = nights.first { path.append(.night(last)) }
            } label: {
                PillLabel(icon: "waveform", caption: "Letzter Bericht",
                          value: nights.first?.startedAt.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)) ?? "–")
                    .pill()
            }
            .buttonStyle(.plain)
            .disabled(nights.isEmpty)
        }
    }

    private func start() {
        Task {
            await recorder.start(delayMinutes: delayMinutes, sensitivity: sensitivity, context: context)
        }
    }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Night.startedAt, order: .reverse) private var nights: [Night]
    let open: (Night) -> Void

    var body: some View {
        List {
            if nights.isEmpty {
                Text("Noch keine Nächte aufgezeichnet.")
                    .foregroundStyle(Theme.secondaryText)
                    .listRowBackground(Color.clear)
            }
            ForEach(nights) { night in
                Button { open(night) } label: { NightRow(night: night) }
                    .buttonStyle(.plain)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
            }
            .onDelete(perform: delete)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(StarryBackground())
        .navigationTitle("Verlauf")
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            let night = nights[index]
            ClipStorage.deleteFolder(for: night.id)
            context.delete(night)
        }
        try? context.save()
    }
}

struct NightRow: View {
    let night: Night

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(night.title).font(.headline).foregroundStyle(.white)
                Spacer()
                Text("\(Fmt.time(night.listeningFrom)) – \(night.endedAt.map(Fmt.time) ?? "…")")
                    .font(.caption.monospacedDigit()).foregroundStyle(Theme.secondaryText)
            }
            HStack(spacing: 16) {
                ForEach(EventKind.allCases) { kind in
                    let n = night.events(of: kind).count
                    Label("\(n)", systemImage: kind.symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(n > 0 ? kind.color : Theme.secondaryText.opacity(0.6))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(16)
        .themeCard()
    }
}
