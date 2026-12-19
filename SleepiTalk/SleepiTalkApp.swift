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
                .tint(.indigo)
        }
        .modelContainer(for: [Night.self, SoundEvent.self])
    }
}
