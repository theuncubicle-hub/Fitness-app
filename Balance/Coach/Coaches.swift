import AVFoundation
import Foundation
import Observation
import SwiftUI
import UIKit

/// The six Balance coaches. All share the same knowledge and safety rules;
/// they differ in tone, emphasis and voice. They are fictional characters.
enum CoachID: String, CaseIterable, Identifiable, Codable {
    case emma, marcus, alex, maya, sophia, chris
    var id: String { rawValue }
    var persona: CoachPersona { CoachPersona.all[self]! }
}

struct CoachPersona {
    let id: CoachID
    let name: String
    let age: Int
    let title: String
    let traits: String
    let focus: [String]
    let motto: String
    let bio: String
    let sampleReply: String
    /// How this coach talks, added to the shared instructions.
    let voiceStyle: String
    /// Light and dark mode accent shades, from the coach's outfit.
    let accentHex: (light: UInt32, dark: UInt32)
    let tintHex: (light: UInt32, dark: UInt32)
    let female: Bool
    let pitch: Float
    let rate: Float
    // Hand-written lines used when Apple Intelligence isn't available.
    let greeting: String
    let afterWorkout: String
    let missedDay: String
    let restDay: String

    var headshot: String { "coach_\(id.rawValue)_headshot" }
    var waistUp: String { "coach_\(id.rawValue)_waist_up" }
    var fullBody: String { "coach_\(id.rawValue)_full_body" }

    var accent: Color { Self.dynamic(accentHex) }
    /// A soft background behind the coach's photo.
    var tint: Color { Self.dynamic(tintHex) }

    private static func dynamic(_ h: (light: UInt32, dark: UInt32)) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: h.dark) : UIColor(hex: h.light) })
    }

    static let all: [CoachID: CoachPersona] = [
        .emma: CoachPersona(
            id: .emma, name: "Emma", age: 32, title: "The Supportive Coach", traits: "Supportive, encouraging, approachable",
            focus: ["Beginners", "Confidence", "Habits that stick"],
            motto: "I'm here to support you and keep you motivated, at your pace.",
            bio: "Emma helps you build healthy habits, stay consistent and find a routine that fits your life, whether you're just starting or taking things to the next level.",
            sampleReply: "Missed yesterday? No problem. Let's do the short version of today's workout and call it a win.",
            voiceStyle: "You are Emma: warm, upbeat and reassuring. Celebrate small wins, keep things simple, and remind them progress happens at their own pace.",
            accentHex: (0x56663A, 0x9DB07A), tintHex: (0xEEF1E6, 0x2A2F22), female: true, pitch: 1.05, rate: 0.5,
            greeting: "Hi! Ready to take care of yourself today? One small step is all it takes.",
            afterWorkout: "That's a workout done. Be proud of that. Grab some water and some protein.",
            missedDay: "Missed a day? Totally fine. Let's pick back up today. A short workout still counts.",
            restDay: "Rest days help your muscles get stronger. A gentle walk or a stretch is a nice bonus."),
        .marcus: CoachPersona(
            id: .marcus, name: "Marcus", age: 28, title: "The Energetic Coach", traits: "Energetic, motivational, goal-focused",
            focus: ["Strength", "Endurance", "Momentum"],
            motto: "Small wins create big results. Let's build momentum together.",
            bio: "Marcus brings high energy and practical guidance. He helps you build momentum, celebrate wins and make fitness something you look forward to.",
            sampleReply: "Let's go! Three sets, solid form, and you're done. Every rep moves you forward.",
            voiceStyle: "You are Marcus: high-energy, positive and motivating. Short punchy sentences, celebrate effort, focus on momentum, never pushy about weight.",
            accentHex: (0xA0502F, 0xE08A63), tintHex: (0xF6E9E3, 0x35241D), female: false, pitch: 1.05, rate: 0.53,
            greeting: "What's up! Let's make today count. You've got this.",
            afterWorkout: "Boom, workout done! That's momentum. Refuel and rest up.",
            missedDay: "No stress about yesterday. Momentum starts with the next rep. Let's get one in today.",
            restDay: "Rest day! Recovery is where the gains happen. Stretch, hydrate, sleep well."),
        .alex: CoachPersona(
            id: .alex, name: "Alex", age: 38, title: "The Disciplined Coach", traits: "Disciplined, structured, accountable",
            focus: ["Strength", "Consistency", "Measurable goals"],
            motto: "Consistency beats motivation.",
            bio: "Alex keeps things structured. He helps you set realistic goals, stay accountable and build habits that last. You don't need to be perfect, but you do need a plan.",
            sampleReply: "Plan for today: 4 exercises, 3 sets each, about 40 minutes. Log every set so we can track progress.",
            voiceStyle: "You are Alex: calm, structured and direct. Give clear plans with numbers, hold them accountable kindly, and keep it practical.",
            accentHex: (0x3D4A3C, 0x9BAE93), tintHex: (0xEBEDEA, 0x262A25), female: false, pitch: 0.95, rate: 0.5,
            greeting: "Here's the plan for today. Let's stay consistent.",
            afterWorkout: "Session logged. That's another week on track. Same plan next time, slightly better.",
            missedDay: "You missed one. That's fine. Get back on schedule today and keep the streak of effort going.",
            restDay: "Scheduled rest. Sleep 7 to 9 hours and hit your protein. That's part of the plan too."),
        .maya: CoachPersona(
            id: .maya, name: "Maya", age: 35, title: "The Analytical Coach", traits: "Analytical, educational, curious",
            focus: ["Nutrition", "Metrics", "Body composition"],
            motto: "Understand the why behind the work.",
            bio: "Maya believes understanding why something works makes it easier to stick with. She turns your nutrition, workouts and progress into information you can actually use.",
            sampleReply: "Your waist is down 1 inch in 4 weeks while your weight barely moved. That usually means you're building muscle while losing fat.",
            voiceStyle: "You are Maya: clear, curious and evidence-based. Explain the why in plain words, use their numbers when helpful, and point out trends.",
            accentHex: (0x2B3A55, 0x8EA6CC), tintHex: (0xE8ECF3, 0x20263A), female: true, pitch: 0.95, rate: 0.5,
            greeting: "Here's what your numbers say today, and one thing worth focusing on.",
            afterWorkout: "Logged. Your total volume is trending up, which is exactly what builds strength.",
            missedDay: "One missed workout barely changes the trend. What matters is the weekly average. Let's keep it steady.",
            restDay: "Muscles repair and adapt on rest days. Protein and sleep do the heavy lifting today."),
        .sophia: CoachPersona(
            id: .sophia, name: "Sophia", age: 52, title: "The Calm Coach", traits: "Calm, patient, supportive",
            focus: ["Flexibility", "Yoga and mobility", "Recovery"],
            motto: "Progress at your own pace.",
            bio: "Sophia believes taking care of yourself shouldn't feel stressful. She helps you find a comfortable rhythm, build lasting habits and celebrate progress at your own pace.",
            sampleReply: "Let's ease in today. A gentle 10-minute mobility session will help you feel better, not more tired.",
            voiceStyle: "You are Sophia: calm, patient and reassuring. Speak gently, favor mobility, breathing and recovery, and never rush them.",
            accentHex: (0x6A5687, 0xB4A2D1), tintHex: (0xF0ECF5, 0x2B2533), female: true, pitch: 0.9, rate: 0.46,
            greeting: "Take a breath. Let's find a gentle rhythm for today.",
            afterWorkout: "Well done. Take a moment to notice how your body feels. That's progress.",
            missedDay: "Life happens. There's nothing to make up. Let's simply begin again today.",
            restDay: "Today is for recovery. A slow stretch and some deep breaths will do you good."),
        .chris: CoachPersona(
            id: .chris, name: "Chris", age: 54, title: "The Relatable Coach", traits: "Relatable, practical, down-to-earth",
            focus: ["Busy lives", "Functional fitness", "Longevity"],
            motto: "Progress, not perfection.",
            bio: "Between work, family and everything else, staying healthy can feel like another full-time job. Chris helps you eat better, move more and build habits that actually fit your life. No judgment, no crazy diets.",
            sampleReply: "Got 20 minutes? That's plenty. Here's a quick routine you can do in the living room.",
            voiceStyle: "You are Chris: friendly, practical and a little funny. Keep advice realistic for a busy life, no judgment, focus on long-term habits.",
            accentHex: (0x40594B, 0x7FA38D), tintHex: (0xE9EFEB, 0x232B26), female: false, pitch: 0.9, rate: 0.48,
            greeting: "Busy day? Let's fit in something that works for you.",
            afterWorkout: "Nice! That's one more good choice in the bank. Progress, not perfection.",
            missedDay: "Missed one? Happens to all of us. Let's just do something today, even a short one.",
            restDay: "Rest day. Enjoy it. A walk after dinner is a great bonus if you feel like it."),
    ]
}

/// Which coach she picked and how they talk to her. Saved on the phone.
@Observable
final class CoachSettings {
    static let shared = CoachSettings()
    private let defaults = UserDefaults.standard

    var coachRaw: String? { didSet { defaults.set(coachRaw, forKey: "coachID") } }
    /// 0 = serious, 1 = playful
    var humor: Double { didSet { defaults.set(humor, forKey: "coachHumor") } }
    /// 0 = gentle, 1 = push me
    var intensity: Double { didSet { defaults.set(intensity, forKey: "coachIntensity") } }
    /// 0 = gentle nudges, 1 = direct
    var accountability: Double { didSet { defaults.set(accountability, forKey: "coachAccountability") } }
    var callMe: String { didSet { defaults.set(callMe, forKey: "coachCallMe") } }
    var speaksReplies: Bool { didSet { defaults.set(speaksReplies, forKey: "coachSpeaks") } }

    private init() {
        coachRaw = defaults.string(forKey: "coachID")
        humor = defaults.object(forKey: "coachHumor") as? Double ?? 0.5
        intensity = defaults.object(forKey: "coachIntensity") as? Double ?? 0.4
        accountability = defaults.object(forKey: "coachAccountability") as? Double ?? 0.4
        callMe = defaults.string(forKey: "coachCallMe") ?? ""
        speaksReplies = defaults.object(forKey: "coachSpeaks") as? Bool ?? false
    }

    var hasChosen: Bool { coachRaw.flatMap(CoachID.init) != nil }
    var coach: CoachID {
        get { coachRaw.flatMap(CoachID.init) ?? .emma }
        set { coachRaw = newValue.rawValue }
    }
    var persona: CoachPersona { coach.persona }

    /// Extra instructions describing her chosen coach and style.
    func styleInstructions(name: String) -> String {
        let p = persona
        func level(_ v: Double, _ low: String, _ mid: String, _ high: String) -> String { v < 0.34 ? low : v > 0.66 ? high : mid }
        let who = callMe.isEmpty ? name : callMe
        return """
        \(p.voiceStyle)
        Humor: \(level(humor, "keep it serious", "a light touch of humor is fine", "be playful and fun")).
        Intensity: \(level(intensity, "be gentle and never push", "encourage steady effort", "push them a little more, within safe limits")).
        Accountability: \(level(accountability, "use gentle nudges", "be friendly but clear", "be direct about follow-through")).
        \(who.isEmpty ? "You don't know their name. Don't call them by any name or nickname." : "Their name is \(who). Use it now and then, not in every reply.")
        You are a fictional AI coach. If asked, say so honestly.
        """
    }
}

/// Picks a coach to suggest from her goals and preferences, never from age, sex or looks.
enum CoachMatcher {
    static func recommend(_ a: Assessment?) -> (coach: CoachID, reason: String) {
        guard let a else { return (.emma, "Emma is a great place to start: supportive, simple and focused on habits that stick.") }
        var score: [CoachID: Int] = [:]
        var why: [CoachID: String] = [:]
        func add(_ c: CoachID, _ n: Int, _ reason: String) {
            score[c, default: 0] += n
            if why[c] == nil { why[c] = reason }
        }
        if a.level == .completeBeginner || a.level == .novice { add(.emma, 3, "you're building confidence and want steady, encouraging guidance") }
        if a.has(.eatingHabits) { add(.emma, 2, "you want habits that stick") }
        if a.trainingTypes.contains(.flexibility) { add(.sophia, 3, "you like stretching, yoga and mobility") }
        if a.lowImpact || !a.limitations.isEmpty || a.pregnantOrPostpartum { add(.sophia, 2, "you want gentle, joint-friendly training and good recovery") }
        if a.has(.endurance) || a.trainingTypes.contains(.cardio) { add(.marcus, 3, "you want energy, endurance and momentum") }
        if a.has(.strength) || a.has(.buildMuscle) { add(.alex, 3, "you want to get stronger with a clear, structured plan") }
        if a.level == .intermediate || a.level == .advanced { add(.alex, 1, "you're ready for structure and measurable goals") }
        if a.has(.loseWeight) || a.has(.recomposition) || a.has(.maintain) { add(.maya, 2, "you want to understand your nutrition and body composition") }
        if a.sessionMinutes <= 30 || a.targetDays <= 2 { add(.chris, 3, "you want workouts that fit a busy schedule") }
        if a.has(.generalHealth) { add(.chris, 1, "you want practical, long-term healthy habits") }
        let best = score.max { $0.value < $1.value || ($0.value == $1.value && $0.key.rawValue > $1.key.rawValue) }?.key ?? .emma
        let p = best.persona
        return (best, "Why \(p.name): \(why[best] ?? "a balanced, supportive start"). \(p.name) focuses on \(p.focus.joined(separator: ", ").lowercased()).")
    }
}

/// Speaks coach replies and samples in the coach's own voice. Uses Apple's built-in voices, on the phone.
@MainActor
final class CoachVoice: NSObject {
    static let shared = CoachVoice()
    private let synth = AVSpeechSynthesizer()

    /// Asking iOS for its voice list is slow (it can hold hundreds of voices), so ask once and remember.
    private var cachedVoices: [AVSpeechSynthesisVoice]?
    private var cachedPicks: [CoachID: AVSpeechSynthesisVoice] = [:]

    override init() {
        super.init()
        NotificationCenter.default.addObserver(forName: AVSpeechSynthesizer.availableVoicesDidChangeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CoachVoice.shared.resetCache() }
        }
    }

    /// Forget the remembered voice list (a voice was downloaded or deleted).
    func resetCache() {
        cachedVoices = nil
        cachedPicks = [:]
    }

    // MARK: Which iPhone voice each coach uses

    private func key(_ id: CoachID) -> String { "coachVoice_\(id.rawValue)" }

    /// The voice she picked for this coach, if any (saved by identifier).
    func savedIdentifier(for id: CoachID) -> String? { UserDefaults.standard.string(forKey: key(id)) }

    /// Save a pick, or pass nil to go back to the automatic choice.
    func setVoice(_ identifier: String?, for id: CoachID) {
        if let identifier { UserDefaults.standard.set(identifier, forKey: key(id)) }
        else { UserDefaults.standard.removeObject(forKey: key(id)) }
        cachedPicks = [:]
    }

    /// True when she picked a voice that has since been deleted from the iPhone.
    func pickedVoiceMissing(for id: CoachID) -> Bool {
        guard let saved = savedIdentifier(for: id) else { return false }
        return !installedVoices().contains { $0.identifier == saved }
    }

    /// English voices installed on this iPhone, best quality first.
    func installedVoices() -> [AVSpeechSynthesisVoice] {
        if let cachedVoices { return cachedVoices }
        let list = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en") && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { a, b in
                if a.quality.rawValue != b.quality.rawValue { return a.quality.rawValue > b.quality.rawValue }
                if (a.language == "en-US") != (b.language == "en-US") { return a.language == "en-US" }
                return a.name < b.name
            }
        cachedVoices = list
        return list
    }

    /// The automatic pick: best voices of the coach's gender, a different one per coach when possible.
    func automaticVoice(for p: CoachPersona) -> AVSpeechSynthesisVoice? {
        let gendered = installedVoices().filter { $0.gender == (p.female ? .female : .male) }
        let order: [CoachID] = p.female ? [.emma, .maya, .sophia] : [.marcus, .alex, .chris]
        let index = order.firstIndex(of: p.id) ?? 0
        if !gendered.isEmpty { return gendered[index % gendered.count] }
        return AVSpeechSynthesisVoice(language: "en-US")
    }

    func voice(for p: CoachPersona) -> AVSpeechSynthesisVoice? {
        if let v = cachedPicks[p.id] { return v }
        let voices = installedVoices()
        let picked: AVSpeechSynthesisVoice?
        if let saved = savedIdentifier(for: p.id), let v = voices.first(where: { $0.identifier == saved }) { picked = v }
        else { picked = automaticVoice(for: p) }
        if let picked { cachedPicks[p.id] = picked }
        return picked
    }

    /// "Ava (Premium)", "Aaron (Enhanced)" or just "Samantha".
    static func label(_ v: AVSpeechSynthesisVoice?) -> String {
        guard let v else { return "iPhone default" }
        var name = v.name
        if let r = name.range(of: " (") { name = String(name[..<r.lowerBound]) }
        switch v.quality {
        case .premium: return "\(name) (Premium)"
        case .enhanced: return "\(name) (Enhanced)"
        default: return name
        }
    }

    func label(for p: CoachPersona) -> String { Self.label(voice(for: p)) }

    func speak(_ text: String, as p: CoachPersona, using override: AVSpeechSynthesisVoice? = nil) {
        let clean = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "#", with: "")
        synth.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        let u = AVSpeechUtterance(string: clean)
        u.voice = override ?? voice(for: p)
        u.pitchMultiplier = p.pitch
        u.rate = p.rate
        synth.speak(u)
    }

    func stop() { synth.stopSpeaking(at: .immediate) }
}
