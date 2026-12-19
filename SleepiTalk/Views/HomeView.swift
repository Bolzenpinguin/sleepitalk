import SwiftData
import SwiftUI

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(RecordingController.self) private var recorder
    @Query(sort: \Night.startedAt, order: .reverse) private var nights: [Night]

    @AppStorage("delayMinutes") private var delayMinutes = 15
    @AppStorage("sensitivity") private var sensitivityRaw = Sensitivity.medium.rawValue
    @State private var path: [Night] = []

    private let delayOptions = [0, 15, 30, 45, 60]

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section { startCard }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                if !nights.isEmpty {
                    Section("Vergangene Nächte") {
                        ForEach(nights) { night in
                            NavigationLink(value: night) { NightRow(night: night) }
                        }
                        .onDelete(perform: delete)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(NightBackground())
            .navigationTitle("SleepiTalk")
            .navigationDestination(for: Night.self) { NightDetailView(night: $0) }
            #if DEBUG
            .toolbar {
                Button("Demo", systemImage: "wand.and.stars") { DemoData.insertNight(into: context) }
            }
            #endif
        }
        .fullScreenCover(isPresented: .constant(recorder.phase != .idle)) {
            RecordingView()
        }
        .onChange(of: recorder.finishedNight) { _, night in
            guard let night else { return }
            path = [night]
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
            await recorder.recoverUnfinished(nights, context: context)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-demoNight") {
                path = [DemoData.insertNight(into: context)]
            }
            #endif
        }
    }

    private var startCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.yellow, .indigo)
                VStack(alignment: .leading) {
                    Text("Bereit für die Nacht?").font(.title2.bold())
                    Text("Reden, Schnarchen & Husten werden erkannt.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Aufnahme starten nach", systemImage: "timer").font(.subheadline.weight(.semibold))
                Picker("Verzögerung", selection: $delayMinutes) {
                    ForEach(delayOptions, id: \.self) { m in
                        Text(m == 0 ? "Sofort" : "\(m) min").tag(m)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 8) {
                Label("Empfindlichkeit", systemImage: "ear").font(.subheadline.weight(.semibold))
                Picker("Empfindlichkeit", selection: $sensitivityRaw) {
                    ForEach(Sensitivity.allCases) { Text($0.title).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
            }

            Button {
                Task {
                    await recorder.start(delayMinutes: delayMinutes,
                                         sensitivity: Sensitivity(rawValue: sensitivityRaw) ?? .medium,
                                         context: context)
                }
            } label: {
                Label("Gute Nacht – Aufnahme starten", systemImage: "record.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)

            Text("Tipp: iPhone ans Ladegerät, Mikrofon Richtung Bett. Der Bildschirm darf sich sperren.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24))
        .padding(.vertical, 8)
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
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(night.title).font(.headline)
                Spacer()
                Text("\(Fmt.time(night.listeningFrom)) – \(night.endedAt.map(Fmt.time) ?? "…")")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 14) {
                ForEach(EventKind.allCases) { kind in
                    let n = night.events(of: kind).count
                    Label("\(n)", systemImage: kind.symbol)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(n > 0 ? kind.color : .secondary)
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct NightBackground: View {
    var body: some View {
        LinearGradient(colors: [Color(red: 0.05, green: 0.05, blue: 0.16), .black],
                       startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}
