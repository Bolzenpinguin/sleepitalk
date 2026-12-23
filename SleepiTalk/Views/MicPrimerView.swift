import SwiftUI

/// Explains why the microphone is needed before iOS asks for it.
struct MicPrimerView: View {
    let onContinue: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image(systemName: "mic.fill")
                .font(.largeTitle).foregroundStyle(Theme.accent)
            Text("SleepiTalk braucht dein Mikrofon").font(.title2.bold())
            row("moon.zzz.fill", "Es hört nur zu, während eine Aufnahme läuft.")
            row("scissors", "Gespeichert werden nur kurze Clips von Reden, Schnarchen und Husten.")
            row("lock.fill", "Die Aufnahmen werden auf deinem iPhone ausgewertet und bleiben dort, bis du sie selbst teilst.")
            Spacer(minLength: 0)
            Button(action: onContinue) {
                Text("Weiter").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            .foregroundStyle(Theme.bgTop)
        }
        .padding(28)
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.card)
    }

    private func row(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 26)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
