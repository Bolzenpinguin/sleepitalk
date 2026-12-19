import AVFoundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class ClipPlayer {
    private(set) var playingID: PersistentIdentifier?
    private(set) var progress: Double = 0
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func isPlaying(_ event: SoundEvent) -> Bool { playingID == event.persistentModelID }

    func toggle(_ event: SoundEvent) {
        if isPlaying(event) { stop(); return }
        play(event)
    }

    func play(_ event: SoundEvent) {
        stop()
        guard let url = event.clipURL else { return }
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            let player = try AVAudioPlayer(contentsOf: url)
            player.prepareToPlay()
            player.play()
            self.player = player
            playingID = event.persistentModelID
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
        } catch {
            print("Playback failed: \(error)")
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        player?.stop()
        player = nil
        playingID = nil
        progress = 0
    }

    private func tick() {
        guard let player else { return }
        if !player.isPlaying { stop(); return }
        progress = player.duration > 0 ? player.currentTime / player.duration : 0
    }
}
