import SwiftUI

struct RecordingView: View {
    @Environment(RecordingController.self) private var recorder
    @State private var confirmStop = false

    var body: some View {
        ZStack {
            StarryBackground(dimmed: true)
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
        .alert("Hinweis", isPresented: Binding(
            get: { recorder.errorMessage != nil },
            set: { if !$0 { recorder.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(recorder.errorMessage ?? "")
        }
    }

    private func recording(now: Date) -> some View {
        let night = recorder.night
        let listenFrom = night?.listeningFrom ?? now
        let startedAt = night?.startedAt ?? now
        let waiting = now < listenFrom
        let delay = max(1, listenFrom.timeIntervalSince(startedAt))
        let progress = waiting ? now.timeIntervalSince(startedAt) / delay : 1

        return VStack(spacing: 26) {
            Wordmark().opacity(0.6).padding(.top, 12)
            Spacer()

            Text(now, format: .dateTime.hour().minute())
                .font(.system(size: 72, weight: .thin, design: .rounded))
                .foregroundStyle(.white.opacity(0.8))
                .monospacedDigit()

            ZStack {
                Circle().fill(Theme.dialOuter.opacity(0.7))
                Circle().stroke(Color.white.opacity(0.06), lineWidth: 10).padding(14)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(waiting ? Theme.accent : (recorder.liveKind?.color ?? Theme.accent),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(14)
                    .opacity(waiting ? 1 : 0.45 + Double(recorder.level) * 0.55)
                    .shadow(color: Theme.accent.opacity(0.5), radius: 10)
                    .animation(.easeOut(duration: 0.3), value: recorder.level)

                VStack(spacing: 8) {
                    if waiting {
                        Image(systemName: "moon.zzz.fill").font(.title).foregroundStyle(Theme.accent)
                        Text("Schlaf schön ein").font(.headline)
                        Text(timerInterval: now...listenFrom, countsDown: true)
                            .font(.system(.title2, design: .rounded, weight: .semibold))
                            .monospacedDigit()
                        Text("bis zur Aufnahme").font(.caption).foregroundStyle(Theme.secondaryText)
                    } else {
                        Image(systemName: recorder.liveKind?.symbol ?? "waveform")
                            .font(.largeTitle)
                            .foregroundStyle(recorder.liveKind?.color ?? Theme.accent)
                            .symbolEffect(.variableColor.iterative, options: .repeating, isActive: recorder.liveKind == nil)
                        Text(recorder.liveKind?.title ?? "Höre zu").font(.headline)
                        Text("seit \(Fmt.time(listenFrom))").font(.caption).foregroundStyle(Theme.secondaryText)
                    }
                }
                .foregroundStyle(.white)
            }
            .frame(width: 250, height: 250)

            HStack(spacing: 10) {
                ForEach(EventKind.allCases) { kind in
                    HStack(spacing: 8) {
                        Image(systemName: kind.symbol).foregroundStyle(kind.color)
                        Text("\(night?.events(of: kind).count ?? 0)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Theme.card.opacity(0.8), in: Capsule())
                    .overlay(Capsule().stroke(recorder.liveKind == kind ? kind.color : Theme.cardStroke))
                }
            }
            .opacity(waiting ? 0.4 : 1)

            if let wakeAt = recorder.wakeAt {
                Label(now < wakeAt ? "Wecker um \(Fmt.time(wakeAt))" : "Wecker klingelte um \(Fmt.time(wakeAt))",
                      systemImage: "alarm.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
            }

            Spacer()

            Button {
                confirmStop = true
            } label: {
                Label("Guten Morgen – beenden", systemImage: "sun.horizon.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.card.opacity(0.9), in: Capsule())
                    .overlay(Capsule().stroke(Theme.accent.opacity(0.6), lineWidth: 1))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
            .confirmationDialog("Aufnahme beenden?", isPresented: $confirmStop, titleVisibility: .visible) {
                Button("Beenden & auswerten") { Task { await recorder.stop() } }
                Button("Weiter aufnehmen", role: .cancel) {}
            }
        }
    }

    private var processing: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large).tint(Theme.accent)
            Text("Deine Nacht wird ausgewertet …").font(.title3)
            Text("Gesprochenes wird auf dem Gerät transkribiert\nund zusammengefasst.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
        .foregroundStyle(.white)
    }
}
