import SwiftUI

struct RecordingView: View {
    @Environment(RecordingController.self) private var recorder
    @State private var confirmStop = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if recorder.phase == .processing {
                processing
            } else {
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    recording(now: ctx.date)
                }
            }
        }
        .preferredColorScheme(.dark)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func recording(now: Date) -> some View {
        let night = recorder.night
        let listenFrom = night?.listeningFrom ?? now
        let waiting = now < listenFrom

        return VStack(spacing: 28) {
            Spacer()
            Text(now, format: .dateTime.hour().minute())
                .font(.system(size: 84, weight: .thin, design: .rounded))
                .foregroundStyle(.white.opacity(0.75))
                .monospacedDigit()

            Group {
                if waiting {
                    VStack(spacing: 6) {
                        Text("Schlaf schön ein 😴")
                        HStack(spacing: 4) {
                            Text("Aufnahme beginnt in")
                            Text(timerInterval: now...listenFrom, countsDown: true).monospacedDigit()
                        }
                        .foregroundStyle(.secondary)
                    }
                } else {
                    VStack(spacing: 6) {
                        Label("Höre zu", systemImage: "waveform")
                            .symbolEffect(.variableColor.iterative, options: .repeating)
                        Text("seit \(Fmt.time(listenFrom))").foregroundStyle(.secondary)
                    }
                }
            }
            .font(.title3)
            .foregroundStyle(.white.opacity(0.8))

            if !waiting {
                LevelMeter(level: recorder.level, kind: recorder.liveKind)
                    .frame(height: 6)
                    .padding(.horizontal, 60)

                HStack(spacing: 28) {
                    ForEach(EventKind.allCases) { kind in
                        VStack(spacing: 6) {
                            Image(systemName: kind.symbol)
                                .font(.title2)
                                .foregroundStyle(recorder.liveKind == kind ? kind.color : .white.opacity(0.4))
                            Text("\(night?.events(of: kind).count ?? 0)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(.white.opacity(0.7))
                        }
                    }
                }
            }

            Spacer()

            Button {
                confirmStop = true
            } label: {
                Label("Guten Morgen – beenden", systemImage: "sun.horizon.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.bordered)
            .tint(.orange)
            .controlSize(.large)
            .padding(.horizontal, 32)
            .padding(.bottom, 24)
            .confirmationDialog("Aufnahme beenden?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Beenden & auswerten") { Task { await recorder.stop() } }
                Button("Weiter aufnehmen", role: .cancel) {}
            }
        }
    }

    private var processing: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large)
            Text("Deine Nacht wird ausgewertet …").font(.title3)
            Text("Gesprochenes wird auf dem Gerät transkribiert\nund zusammengefasst.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.white)
    }
}

struct LevelMeter: View {
    let level: Float
    let kind: EventKind?

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule()
                    .fill(kind?.color ?? .white.opacity(0.5))
                    .frame(width: max(6, geo.size.width * CGFloat(level)))
                    .animation(.easeOut(duration: 0.25), value: level)
            }
        }
    }
}
