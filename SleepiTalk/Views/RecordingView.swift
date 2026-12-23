import SwiftUI

struct RecordingView: View {
    @Environment(RecordingController.self) private var recorder
    @State private var confirmStop = false

    var body: some View {
        ZStack {
            Palette.bgNight.ignoresSafeArea()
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
        let waiting = now < listenFrom
        let tone = waiting ? Palette.accent : recorder.liveKind?.color ?? Palette.accent

        return VStack(spacing: 26) {
            Spacer()

            Text(now, format: .dateTime.hour().minute())
                .font(.system(size: 80, weight: .regular, design: .serif))
                .foregroundStyle(Palette.textMuted)
                .monospacedDigit()

            HStack(spacing: 16) {
                Image(systemName: waiting ? "hourglass" : recorder.liveKind?.symbol ?? "waveform")
                    .font(.title)
                    .foregroundStyle(tone)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: 4) {
                    if waiting {
                        Text("Schlaf schön ein").font(.serif(.title2))
                        HStack(spacing: 4) {
                            Text("Ich höre zu in")
                            Text(timerInterval: now...listenFrom, countsDown: true).monospacedDigit()
                        }
                        .font(.subheadline).foregroundStyle(Palette.textMuted)
                    } else {
                        Text(recorder.liveKind?.title ?? "Ich höre zu").font(.serif(.title2))
                        Text("seit \(Fmt.time(listenFrom))").font(.subheadline).foregroundStyle(Palette.textMuted)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .padding(.bottom, SpeechBubble.tail)
            .background(Palette.surface, in: SpeechBubble())
            // The outline follows the loudness, so you can see that the microphone works.
            .overlay(SpeechBubble().stroke(tone, lineWidth: waiting ? 1 : 1 + CGFloat(recorder.level) * 6))
            .animation(.easeOut(duration: 0.3), value: recorder.level)
            .padding(.horizontal, 28)

            HStack(spacing: 10) {
                ForEach(EventKind.allCases) { kind in
                    HStack(spacing: 8) {
                        Image(systemName: kind.symbol).foregroundStyle(kind.color)
                        Text("\(night?.events(of: kind).count ?? 0)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(Palette.text)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Palette.surface, in: Capsule())
                    .overlay(Capsule().stroke(recorder.liveKind == kind ? kind.color : Palette.border))
                }
            }
            .opacity(waiting ? 0.4 : 1)

            if let wakeAt = recorder.wakeAt {
                Label(now < wakeAt ? "Wecker um \(Fmt.time(wakeAt))" : "Wecker klingelte um \(Fmt.time(wakeAt))",
                      systemImage: "alarm.fill")
                    .font(.subheadline)
                    .foregroundStyle(Palette.textMuted)
            }

            Spacer()

            Button {
                confirmStop = true
            } label: {
                Label("Guten Morgen – beenden", systemImage: "sun.horizon.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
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
            ProgressView().controlSize(.large).tint(Palette.accent)
            Text("Deine Nacht wird ausgewertet …").font(.serif(.title2))
            Text("Gesprochenes wird auf dem Gerät transkribiert\nund zusammengefasst.")
                .multilineTextAlignment(.center)
                .font(.subheadline)
                .foregroundStyle(Palette.textMuted)
        }
        .foregroundStyle(Palette.text)
    }
}
