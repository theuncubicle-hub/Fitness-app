import AVFoundation
import HealthKit
import Foundation

/// Sounds for guided walks: chimes, countdown beeps, an optional step beat, and the voice coach.
/// Plays alongside her own music, lowering it briefly when the coach speaks.
final class WalkAudio: NSObject, AVSpeechSynthesizerDelegate {
    enum Chime { case up, down, beep, finish, tick, milestone }

    var voiceOn = true
    var chimesOn = true

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let beatPlayer = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [Chime: AVAudioPCMBuffer] = [:]
    private var silence: AVAudioPCMBuffer?
    private let speaker = AVSpeechSynthesizer()
    private var beatTimer: DispatchSourceTimer?
    private lazy var voice: AVSpeechSynthesisVoice? = Self.bestVoice()

    override init() {
        super.init()
        speaker.delegate = self
        engine.attach(player)
        engine.attach(beatPlayer)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.connect(beatPlayer, to: engine.mainMixerNode, format: format)
        buffers[.up] = tones([(660, 0.12), (880, 0.18)], volume: 0.5)
        buffers[.down] = tones([(880, 0.12), (587, 0.2)], volume: 0.5)
        buffers[.beep] = tones([(1046, 0.09)], volume: 0.45)
        buffers[.finish] = tones([(523, 0.12), (659, 0.12), (784, 0.12), (1046, 0.3)], volume: 0.5)
        buffers[.milestone] = tones([(784, 0.08), (1046, 0.08), (1318, 0.16)], volume: 0.45)
        buffers[.tick] = tones([(1600, 0.025)], volume: 0.25)
        silence = tones([(0, 1.0)], volume: 0)
    }

    /// Picks the most natural English voice installed on her iPhone.
    static func bestVoice() -> AVSpeechSynthesisVoice? {
        let lang = Locale.current.language.languageCode?.identifier == "en" ? AVSpeechSynthesisVoice.currentLanguageCode() : "en-US"
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == lang }
        func rank(_ v: AVSpeechSynthesisVoice) -> Int {
            switch v.quality {
            case .premium: return 3
            case .enhanced: return 2
            default: return 1
            }
        }
        return voices.max { rank($0) < rank($1) } ?? AVSpeechSynthesisVoice(language: lang)
    }

    func start() {
        setSession(ducking: false)
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try? engine.start() }
        player.play()
        beatPlayer.play()
        // A silent loop keeps the session alive with the screen locked, so cues keep coming.
        if let silence { player.scheduleBuffer(silence, at: nil, options: .loops) }
    }

    func stop() {
        setBeat(0)
        speaker.stopSpeaking(at: .immediate)
        player.stop()
        beatPlayer.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func play(_ chime: Chime) {
        guard chimesOn || chime == .tick, let b = buffers[chime], engine.isRunning else { return }
        player.scheduleBuffer(b, at: nil, options: .interrupts) { [weak self] in
            guard let self, let silence = self.silence, self.engine.isRunning else { return }
            self.player.scheduleBuffer(silence, at: nil, options: .loops)
        }
    }

    /// A soft tick at the target steps per minute (0 turns it off).
    func setBeat(_ stepsPerMinute: Int) {
        beatTimer?.cancel()
        beatTimer = nil
        guard stepsPerMinute > 0, let tick = buffers[.tick] else { return }
        let timer = DispatchSource.makeTimerSource(queue: .global(qos: .userInitiated))
        let interval = 60.0 / Double(stepsPerMinute)
        timer.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(2))
        timer.setEventHandler { [weak self] in
            guard let self, self.engine.isRunning else { return }
            self.beatPlayer.scheduleBuffer(tick, at: nil)
        }
        timer.resume()
        beatTimer = timer
    }

    func say(_ text: String) {
        guard voiceOn, !text.isEmpty else { return }
        setSession(ducking: true)
        let u = AVSpeechUtterance(string: text)
        u.voice = voice
        u.rate = 0.5
        u.pitchMultiplier = 1.03
        u.postUtteranceDelay = 0.1
        speaker.speak(u)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        if !synthesizer.isSpeaking { setSession(ducking: false) }
    }

    private func setSession(ducking: Bool) {
        let options: AVAudioSession.CategoryOptions = ducking ? [.mixWithOthers, .duckOthers] : [.mixWithOthers]
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: options)
    }

    /// Builds a short melody with soft fades so it doesn't click.
    private func tones(_ notes: [(Double, Double)], volume: Float) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let total = AVAudioFrameCount(notes.reduce(0) { $0 + $1.1 } * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: total), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = total
        var i = 0
        for (freq, duration) in notes {
            let frames = Int(duration * rate)
            let fade = max(1, min(frames / 4, Int(0.012 * rate)))
            for n in 0..<frames where i < Int(total) {
                let env = Float(min(1, Double(min(n, frames - n)) / Double(fade)))
                let wave = freq > 0 ? Float(sin(2 * .pi * freq * Double(n) / rate)) + 0.25 * Float(sin(4 * .pi * freq * Double(n) / rate)) : 0
                data[i] = wave * env * volume * 0.8
                i += 1
            }
        }
        return buffer
    }
}

/// What the coach says. Lots of variations so walks don't sound repetitive.
enum WalkCoach {
    static func pick(_ options: [String]) -> String { options.randomElement() ?? "" }

    static func start(_ program: WalkProgram, name: String) -> String {
        let hi = name.isEmpty ? "" : "\(name), "
        if program.activity != .walking && program.activity != .hiking {
            return "\(hi)let's go. \(program.isOpenEnded ? "I'll keep time." : "\(program.minutes) minutes.")"
        }
        if program.isOpenEnded { return pick(["\(hi)let's go. I'll count your steps and time.", "Free walk started. Enjoy it."]) }
        return pick([
            "\(hi)let's do your \(program.name.lowercased()). \(program.minutes) minutes. Start easy.",
            "Here we go: \(program.name.lowercased()), about \(program.minutes) minutes. Ease into it.",
            "\(hi)ready when you are. \(program.minutes) minutes, and I'll tell you every change.",
        ])
    }

    static func segment(_ s: WalkSegment, metric: Bool) -> String {
        let minutes = s.seconds >= 60 ? "\(s.seconds / 60) minute\(s.seconds / 60 == 1 ? "" : "s")" : "\(s.seconds) seconds"
        var line: String
        switch s.phase {
        case .brisk: line = pick(["Pick it up! Brisk pace for \(minutes).", "Brisk time. Lengthen your stride and swing those arms. \(minutes).", "Speed up. \(minutes) of brisk walking. You've got this."])
        case .easy: line = pick(["Nice work. Ease off for \(minutes).", "Recover. Easy pace for \(minutes). Breathe it out.", "Slow it down. \(minutes) easy."])
        case .steady: line = pick(["Steady pace for \(minutes). Find your rhythm.", "Lock into a steady pace. \(minutes).", "\(minutes) steady. Tall posture, relaxed shoulders."])
        case .warmup: line = "Warm up. Easy pace for \(minutes)."
        case .cooldown: line = pick(["Cool down. Slow and easy for \(minutes).", "Last part. Bring it down for \(minutes)."])
        case .move: line = "\(s.title). \(s.cue)"
        case .mindful: line = s.cue
        case .free, .active: line = ""
        }
        if let mph = s.speedMph {
            line += " Set the \(s.device) to \(WalkPrograms.speedText(mph, metric: metric))"
            if let incline = s.incline { line += ", incline \(Int(incline)) percent" }
            line += "."
        }
        return line
    }

    static func paceLow() -> String { pick(["A little faster. Quicker, shorter steps.", "Pick up the pace just a bit.", "You've got more in you. Speed up a touch.", "Quicken your steps. Arms help."]) }
    static func paceHigh() -> String { pick(["Ease up a little. Save some energy.", "Nice and strong. You can slow down slightly.", "A touch slower. This is meant to feel comfortable."]) }
    static func onPace() -> String { pick(["Right on pace. Keep it there.", "Perfect pace.", "That's the rhythm. Hold it.", "Spot on. Looking strong."]) }
    static func halfway() -> String { pick(["Halfway there!", "Halfway done. Great work.", "That's half. The second half goes faster."]) }
    static func encourage() -> String { pick(["Shoulders down, chin up.", "Breathe deep. You're doing great.", "Every step counts.", "Strong and steady.", "Keep those arms moving.", "This is time for you. Enjoy it."]) }
    static func lastMinute() -> String { pick(["One minute left in this round.", "Last minute. Finish strong.", "One more minute."]) }
    static func stepMilestone(_ steps: Int) -> String { pick(["\(steps.formatted()) steps!", "That's \(steps.formatted()) steps on this walk.", "\(steps.formatted()) steps. Keep going."]) }
    static func dailyGoal() -> String { pick(["You just hit your daily step goal!", "Daily step goal done. Amazing."]) }

    static func finish(steps: Int, minutes: Int) -> String {
        pick(["Walk complete! \(minutes) minutes and \(steps.formatted()) steps. Great job.",
              "You did it. \(steps.formatted()) steps in \(minutes) minutes. Be proud of that.",
              "That's a wrap. \(minutes) minutes, \(steps.formatted()) steps. Nice work."])
    }
}
