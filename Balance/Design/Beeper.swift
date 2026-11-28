import AVFoundation
import UIKit

/// Countdown beeps for the warm-up, rest and cool-down timers:
/// a short beep at 5, 4, 3, 2 and 1 seconds left, then one long beep at zero.
/// Plays alongside her music instead of stopping it.
@MainActor
final class Beeper {
    static let shared = Beeper()
    nonisolated static let enabledKey = "countdownBeeps"

    private var short: AVAudioPlayer?
    private var long: AVAudioPlayer?

    var isEnabled: Bool { UserDefaults.standard.object(forKey: Self.enabledKey) as? Bool ?? true }

    /// Call once per second while a timer runs. Beeps only in the last 5 seconds.
    func countdown(secondsLeft: Int) {
        guard (1...5).contains(secondsLeft) else { return }
        guard isEnabled else { return }
        activate()
        if short == nil { short = player("beep-short") }
        short?.currentTime = 0
        short?.play()
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }

    /// The long beep when a timer reaches zero.
    func finish() {
        guard isEnabled else { Haptics.success(); return }
        activate()
        if long == nil { long = player("beep-long") }
        long?.currentTime = 0
        long?.play()
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func activate() {
        let session = AVAudioSession.sharedInstance()
        if session.category != .playback {
            try? session.setCategory(.playback, options: [.mixWithOthers])
        }
        try? session.setActive(true)
    }

    private func player(_ name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let p = try? AVAudioPlayer(contentsOf: url)
        p?.volume = 1
        p?.prepareToPlay()
        return p
    }
}
