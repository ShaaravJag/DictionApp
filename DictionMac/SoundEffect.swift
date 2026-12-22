import AppKit

/// The quiet sounds when recording starts and finishes.
enum SoundEffect: String {
    case start = "Tink"
    case finish = "Pop"

    @MainActor
    func play(if enabled: Bool) {
        guard enabled, let sound = NSSound(named: rawValue) else { return }
        sound.volume = 0.25
        sound.play()
    }
}
