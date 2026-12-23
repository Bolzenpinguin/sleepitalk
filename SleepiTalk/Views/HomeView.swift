import AVFoundation
import SwiftData
import SwiftUI

enum Route: Hashable {
    case history
    case trends
    case night(Night)
}

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(RecordingController.self) private var recorder
    @Query(sort: \Night.startedAt, order: .reverse) private var nights: [Night]

    @AppStorage("delayMinutes") private var delayMinutes = 15
    @AppStorage("sensitivity") private var sensitivityRaw = Sensitivity.medium.rawValue
    @AppStorage("tonightFactors") private var tonightRaw = ""
    @AppStorage("alarmEnabled") private var alarmEnabled = false
    @AppStorage("alarmMinutes") private var alarmMinutes = 7 * 60
    @State private var showMicPrimer = false
    @State private var alarmHint = false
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
                    alarmCard
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Was war heute?", systemImage: "tag.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                        FactorPicker(selection: tonight)
                    }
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Trends", systemImage: "chart.bar.xaxis") { path.append(.trends) }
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
                case .trends: TrendsView()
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
        .sheet(isPresented: $showMicPrimer) {
            MicPrimerView {
                showMicPrimer = false
                begin()
            }
        }
        .alert("Wecker nicht erlaubt", isPresented: $alarmHint) {
            Button("Einstellungen öffnen") { openSettings() }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Erlaube SleepiTalk in den Einstellungen, Wecker zu stellen.")
        }
        .alert("Hinweis", isPresented: Binding(
            get: { recorder.errorMessage != nil && recorder.phase == .idle },
            set: { if !$0 { recorder.errorMessage = nil } }
        )) {
            if AVAudioApplication.shared.recordPermission == .denied {
                Button("Einstellungen öffnen") { openSettings() }
            }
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
            if ProcessInfo.processInfo.arguments.contains("-demoHistory") {
                DemoData.insertHistory(into: context)
                path = [.trends]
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

    private var alarmCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "alarm.fill").font(.title3)
                .foregroundStyle(alarmEnabled ? Theme.accent : Theme.secondaryText)
            Text("Wecker").font(.headline)
            Spacer()
            if alarmEnabled {
                DatePicker("Weckzeit", selection: alarmTime, displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            Toggle("Wecker", isOn: Binding(get: { alarmEnabled }, set: setAlarm)).labelsHidden()
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .themeCard()
    }

    private var alarmTime: Binding<Date> {
        Binding {
            Calendar.current.date(bySettingHour: alarmMinutes / 60, minute: alarmMinutes % 60, second: 0, of: .now) ?? .now
        } set: {
            let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
            alarmMinutes = (c.hour ?? 7) * 60 + (c.minute ?? 0)
        }
    }

    private func setAlarm(_ on: Bool) {
        alarmEnabled = on
        guard on else { return }
        Task {
            if await !WakeAlarm.requestPermission() {
                alarmEnabled = false
                alarmHint = true
            }
        }
    }

    /// Factors picked before going to bed; they move into the night when it starts.
    private var tonight: Binding<Set<Factor>> {
        Binding {
            Set(tonightRaw.split(separator: ",").compactMap { Factor(rawValue: String($0)) })
        } set: {
            tonightRaw = $0.map(\.rawValue).sorted().joined(separator: ",")
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    private func start() {
        if AVAudioApplication.shared.recordPermission == .undetermined {
            showMicPrimer = true
        } else {
            begin()
        }
    }

    private func begin() {
        Task {
            await recorder.start(delayMinutes: delayMinutes, sensitivity: sensitivity, factors: tonight.wrappedValue,
                                 alarmMinutes: alarmEnabled ? alarmMinutes : nil, context: context)
            if recorder.phase == .recording { tonightRaw = "" }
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
                if let mood = night.mood { Text(mood.emoji).accessibilityLabel(mood.title) }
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
