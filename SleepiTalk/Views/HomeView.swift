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
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var path: [Route] = []
    #if DEBUG
    @State private var showGallery = false
    #endif

    private var sensitivity: Sensitivity { Sensitivity(rawValue: sensitivityRaw) ?? .medium }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    promise
                    settings
                    VStack(alignment: .leading, spacing: 12) {
                        SectionTitle("Was war heute?")
                        FactorPicker(selection: tonight)
                    }
                    lastNight
                    if typeSize.isAccessibilitySize { hint }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) { startBar }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("SleepiTalk").font(.serif(.title2, .bold)).fixedSize()
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    #if DEBUG
                    Button("Demo", systemImage: "wand.and.stars") {
                        path.append(.night(DemoData.insertNight(into: context)))
                    }
                    #endif
                    Button("Trends", systemImage: "chart.bar.xaxis") { path.append(.trends) }
                    Button("Verlauf", systemImage: "calendar") { path.append(.history) }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .trends: TrendsView()
                case .history: HistoryView { path.append(.night($0)) }
                case .night(let night): NightDetailView(night: night)
                }
            }
        }
        .tint(Palette.accent)
        .fullScreenCover(isPresented: .constant(recorder.phase != .idle)) {
            RecordingView()
        }
        .onChange(of: recorder.finishedNight) { _, night in
            guard let night else { return }
            path = [.night(night)]
            recorder.finishedNight = nil
        }
        #if DEBUG
        .sheet(isPresented: $showGallery) { DesignGallery() }
        #endif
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
            if ProcessInfo.processInfo.arguments.contains("-trends") { path = [.trends] }
            if ProcessInfo.processInfo.arguments.contains("-history") { path = [.history] }
            if ProcessInfo.processInfo.arguments.contains("-gallery") { showGallery = true }
            if ProcessInfo.processInfo.arguments.contains("-autoStart") { start() }
            #endif
        }
    }

    // MARK: - Sections

    /// Says in one sentence what will happen tonight.
    private var promise: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let from = Fmt.time(ctx.date.addingTimeInterval(Double(delayMinutes) * 60))
            let listen = delayMinutes == 0 ? "Ich höre dir sofort zu" : "Ich höre dir ab \(from) zu"
            Text(alarmEnabled ? "\(listen) und wecke dich um \(Fmt.time(alarmTime.wrappedValue))." : "\(listen).")
                .font(.serif(.title))
                .foregroundStyle(Palette.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(24)
                .padding(.bottom, SpeechBubble.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surfaceRaised, in: SpeechBubble())
        }
    }

    private var settings: some View {
        VStack(spacing: 0) {
            SettingRow(symbol: "hourglass", title: "Zeit zum Einschlafen") {
                Picker("Zeit zum Einschlafen", selection: $delayMinutes) {
                    ForEach(Array(stride(from: 0, through: 60, by: 5)), id: \.self) { m in
                        Text(m == 0 ? "Keine" : "\(m) Min.").tag(m)
                    }
                }
                .labelsHidden()
            }
            Divider().overlay(Palette.border)
            SettingRow(symbol: "alarm", title: "Wecker") {
                if alarmEnabled {
                    DatePicker("Weckzeit", selection: alarmTime, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                }
                Toggle("Wecker", isOn: Binding(get: { alarmEnabled }, set: setAlarm)).labelsHidden()
            }
            Divider().overlay(Palette.border)
            SettingRow(symbol: "ear", title: "Empfindlichkeit") {
                Picker("Empfindlichkeit", selection: $sensitivityRaw) {
                    ForEach(Sensitivity.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .labelsHidden()
            }
        }
        .card()
    }

    @ViewBuilder
    private var lastNight: some View {
        if let night = nights.first {
            let quote = night.sortedEvents.compactMap(\.transcript).last { !$0.isEmpty }
            Button { path.append(.night(night)) } label: {
                VStack(alignment: .leading, spacing: 8) {
                    Text(quote == nil ? "Deine letzte Nacht" : "Das hast du zuletzt gesagt")
                        .font(.subheadline).foregroundStyle(Palette.textMuted)
                    if let quote {
                        Text("„\(quote)“").font(.serif(.title3, .regular)).italic()
                            .multilineTextAlignment(.leading).lineLimit(3)
                    }
                    HStack {
                        KindCounts(night: night)
                        Spacer()
                        Text("Ansehen").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.accent)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card()
            }
            .buttonStyle(.plain)
        }
    }

    private var hint: some View {
        Text("Mit vollem Akku oder am Ladegerät neben dich legen. Bildschirm sperren ist okay, nur die App nicht schließen.")
            .font(.caption).foregroundStyle(Palette.textMuted)
    }

    private var startBar: some View {
        VStack(spacing: 8) {
            Button("Gute Nacht – aufnehmen", systemImage: "mic.fill", action: start)
                .buttonStyle(PrimaryButtonStyle())
            if !typeSize.isAccessibilitySize { hint.multilineTextAlignment(.center) }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 4)
        .background(Palette.bg.ignoresSafeArea())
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
                    .foregroundStyle(Palette.textMuted)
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
        .screenBackground()
        .navigationTitle("Verlauf")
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
                Text(night.title).font(.serif(.headline))
                if let mood = night.mood { Text(mood.emoji).accessibilityLabel(mood.title) }
                Spacer()
                Text("\(Fmt.time(night.listeningFrom)) – \(night.endedAt.map(Fmt.time) ?? "…")")
                    .font(.caption.monospacedDigit()).foregroundStyle(Palette.textMuted)
            }
            HStack {
                KindCounts(night: night)
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(Palette.textMuted)
            }
        }
        .padding(16)
        .card()
    }
}

struct KindCounts: View {
    let night: Night

    var body: some View {
        HStack(spacing: 16) {
            ForEach(EventKind.allCases) { kind in
                let n = night.events(of: kind).count
                Label("\(n)", systemImage: kind.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(n > 0 ? kind.color : Palette.textMuted)
                    .accessibilityLabel("\(kind.title): \(n)")
            }
        }
    }
}
