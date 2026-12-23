import SwiftUI
import SwiftData

@main
struct SleepiTalkApp: App {
    @State private var recorder = RecordingController()

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(recorder)
                .preferredColorScheme(.dark)
                .tint(Palette.accent)
                .foregroundStyle(Palette.text)
        }
        .modelContainer(for: [Night.self, SoundEvent.self])
    }
}
