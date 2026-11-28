import Foundation
import HealthKit
import SwiftUI

/// Kinds of segments in a guided walk. Each has its own color, sound and coaching.
enum WalkPhase: String, Codable, CaseIterable {
    case warmup, brisk, easy, steady, move, cooldown, mindful, free, active

    var label: String {
        switch self {
        case .warmup: return "Warm up"
        case .brisk: return "Brisk"
        case .easy: return "Easy"
        case .steady: return "Steady"
        case .move: return "Move"
        case .cooldown: return "Cool down"
        case .mindful: return "Mindful"
        case .free: return "Walk"
        case .active: return "Active"
        }
    }

    /// Full-screen background during this phase.
    var color: Color {
        switch self {
        case .brisk, .move: return Color(red: 0.76, green: 0.25, blue: 0.12)
        case .easy: return Color(red: 0.06, green: 0.43, blue: 0.34)
        case .steady: return Color(red: 0.70, green: 0.40, blue: 0.05)
        case .warmup, .cooldown: return Color(red: 0.20, green: 0.27, blue: 0.45)
        case .mindful: return Color(red: 0.33, green: 0.25, blue: 0.55)
        case .free: return Color(red: 0.10, green: 0.35, blue: 0.55)
        case .active: return Color(red: 0.04, green: 0.38, blue: 0.40)
        }
    }

    /// Exertion for calorie estimates (METs).
    var met: Double {
        switch self {
        case .brisk: return 4.5
        case .steady: return 3.8
        case .move: return 3.5
        case .easy, .free: return 3.0
        case .warmup, .cooldown: return 2.8
        case .mindful: return 2.5
        case .active: return 6.0
        }
    }
}

struct WalkSegment: Identifiable, Hashable {
    let id = UUID()
    var phase: WalkPhase
    var title: String
    var seconds: Int
    /// Target steps per minute (0 = no target).
    var cadence: Int = 0
    var cue: String = ""
    var symbol: String = "figure.walk"
    /// Treadmill settings, in mph (converted for metric) and percent incline.
    var speedMph: Double? = nil
    var incline: Double? = nil
    /// What to call the machine in spoken cues ("treadmill", "walking pad").
    var device: String = "treadmill"
    /// Exertion override for machines (METs); nil uses the phase's walking value.
    var met: Double? = nil
}

struct WalkProgram: Identifiable, Hashable {
    let id: String
    var name: String
    var tagline: String
    var symbol: String
    var segments: [WalkSegment]
    var usesMetronome: Bool = true
    var isOpenEnded: Bool = false
    var calm: Bool = false
    /// Saved to Apple Health as this kind of workout.
    var activity: HKWorkoutActivityType = .walking
    /// Steps and distance only make sense on your feet.
    var tracksSteps: Bool = true
    var indoor: Bool = false

    static func == (l: WalkProgram, r: WalkProgram) -> Bool { l.id == r.id && l.segments == r.segments }
    func hash(into h: inout Hasher) { h.combine(id) }

    var totalSeconds: Int { segments.reduce(0) { $0 + $1.seconds } }
    var minutes: Int { max(1, totalSeconds / 60) }
    var rounds: Int { segments.filter { $0.phase == .brisk }.count }
}

enum WalkPrograms {
    struct Pace { let brisk: Int; let steady: Int; let easy: Int; let mph: Double }

    static func pace(for level: ExperienceLevel) -> Pace {
        switch level {
        case .completeBeginner: return Pace(brisk: 105, steady: 100, easy: 88, mph: 2.8)
        case .novice: return Pace(brisk: 112, steady: 105, easy: 92, mph: 3.1)
        case .intermediate: return Pace(brisk: 118, steady: 110, easy: 95, mph: 3.4)
        case .advanced: return Pace(brisk: 125, steady: 115, easy: 100, mph: 3.7)
        }
    }

    /// Every program, sized to her level and to the cardio machines she has.
    static func all(level: ExperienceLevel, gear: CardioGear = CardioGear()) -> [WalkProgram] {
        var list = [interval(level), brisk(level)]
        if gear.has(.walkingPad) { list.append(walkingPad(level, maxMph: gear.padMaxMph)) }
        if gear.has(.treadmill) || !gear.answered {
            list.append(treadmill(level, maxMph: gear.answered ? gear.treadmillMaxMph : 10, maxIncline: gear.answered ? gear.treadmillMaxIncline : 12))
        }
        let jogMax = max(gear.has(.walkingPad) ? gear.padMaxMph : 0, gear.has(.treadmill) ? gear.treadmillMaxMph : 0)
        if level >= .novice && jogMax >= 5 {
            list.append(walkJog(level, maxMph: jogMax, device: gear.has(.treadmill) && gear.treadmillMaxMph >= jogMax ? "treadmill" : "walking pad"))
        }
        for kind in [EquipmentKind.exerciseBike, .rower, .elliptical, .stairClimber] where gear.has(kind) {
            list.append(machine(kind, level))
        }
        list += [indoor(level), chair(level), mindful(level), free()]
        return list
    }

    static func program(_ id: String, level: ExperienceLevel, gear: CardioGear = CardioGear()) -> WalkProgram? {
        all(level: level, gear: gear).first { $0.id == id }
    }

    /// Japanese-style interval walking: alternate 3 minutes brisk and 3 minutes easy.
    static func interval(_ level: ExperienceLevel) -> WalkProgram {
        let p = pace(for: level)
        let rounds = [ExperienceLevel.completeBeginner: 3, .novice: 4, .intermediate: 5, .advanced: 5][level] ?? 4
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 180, cadence: p.easy,
                                cue: "Start at an easy, comfortable pace. Let your arms swing.")]
        for r in 1...rounds {
            segs.append(WalkSegment(phase: .brisk, title: "Brisk \(r) of \(rounds)", seconds: 180, cadence: p.brisk,
                                    cue: "Walk fast enough that talking is a little hard. Bend your elbows and swing your arms."))
            segs.append(WalkSegment(phase: .easy, title: "Easy \(r) of \(rounds)", seconds: 180, cadence: p.easy,
                                    cue: "Slow down and catch your breath. Keep moving."))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 120, cadence: p.easy - 5,
                                cue: "Easy steps. Roll your shoulders and breathe out slowly."))
        return WalkProgram(id: "interval", name: "Interval walk", tagline: "3 min brisk, 3 min easy. Burns more than a steady walk.",
                           symbol: "waveform.path.ecg", segments: segs)
    }

    static func brisk(_ level: ExperienceLevel) -> WalkProgram {
        let p = pace(for: level)
        let main = [ExperienceLevel.completeBeginner: 12, .novice: 18, .intermediate: 24, .advanced: 30][level] ?? 18
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 180, cadence: p.easy, cue: "Ease into it.")]
        let blocks = main / 6
        for b in 1...max(1, blocks) {
            segs.append(WalkSegment(phase: .steady, title: "Steady \(b) of \(max(1, blocks))", seconds: 360, cadence: p.steady,
                                    cue: "Hold a steady, purposeful pace. You should be able to talk in short sentences."))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 120, cadence: p.easy - 5, cue: "Slow it down."))
        return WalkProgram(id: "brisk", name: "Brisk walk", tagline: "A steady, feel-good pace with a beat to follow.",
                           symbol: "figure.walk.motion", segments: segs)
    }

    static func treadmill(_ level: ExperienceLevel, maxMph: Double = 10, maxIncline: Double = 12) -> WalkProgram {
        let p = pace(for: level)
        let base = min(p.mph, maxMph - 0.4)
        let steps: [(Double, Double, String)] = [(-0.3, 0, "Easy start"), (0, 1, "Find your pace"), (0.2, 2, "Small climb"),
                                                 (0.4, 3, "Push"), (0.2, 4, "Hill"), (0, 2, "Steady"), (0.3, 1, "Fast finish")]
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 180, cadence: p.easy, cue: "Start slow.",
                                symbol: "figure.walk.treadmill", speedMph: base - 0.5, incline: 0)]
        for (i, s) in steps.enumerated() {
            let phase: WalkPhase = s.1 >= 3 || s.0 >= 0.3 ? .brisk : .steady
            segs.append(WalkSegment(phase: phase, title: s.2, seconds: 180, cadence: phase == .brisk ? p.brisk : p.steady,
                                    cue: i == 0 ? "Hold the handrails only for balance, not support." : "Change the treadmill to the new speed and incline.",
                                    symbol: "figure.walk.treadmill", speedMph: min(maxMph, base + s.0), incline: min(maxIncline, s.1)))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 180, cadence: p.easy - 5, cue: "Bring the incline back to zero.",
                                symbol: "figure.walk.treadmill", speedMph: base - 0.6, incline: 0))
        let trimmed = level == .completeBeginner ? Array(segs.prefix(5)) + [segs.last!] : segs
        return WalkProgram(id: "treadmill", name: "Treadmill pace builder", tagline: "Speed and incline changes called out for you.",
                           symbol: "figure.walk.treadmill", segments: trimmed, indoor: true)
    }

    /// Walking pads have no incline and usually no handrails, so this one plays with speed only.
    static func walkingPad(_ level: ExperienceLevel, maxMph: Double) -> WalkProgram {
        let p = pace(for: level)
        let top = max(1.5, maxMph)
        func mph(_ v: Double) -> Double { min(top, max(1.0, (v * 10).rounded() / 10)) }
        let rounds = [ExperienceLevel.completeBeginner: 3, .novice: 4, .intermediate: 5, .advanced: 6][level] ?? 4
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 180, cadence: p.easy,
                                cue: "Stand in the middle of the belt and look straight ahead, not down.",
                                symbol: "figure.walk.treadmill", speedMph: mph(p.mph - 0.6), device: "walking pad")]
        for r in 1...rounds {
            segs.append(WalkSegment(phase: .brisk, title: "Brisk \(r) of \(rounds)", seconds: 180, cadence: p.brisk,
                                    cue: "Swing your arms and keep your steps quick and light.",
                                    symbol: "figure.walk.treadmill", speedMph: mph(p.mph + 0.4), device: "walking pad"))
            segs.append(WalkSegment(phase: .easy, title: "Easy \(r) of \(rounds)", seconds: 120, cadence: p.easy,
                                    cue: "Ease off and breathe.", symbol: "figure.walk.treadmill", speedMph: mph(p.mph - 0.3), device: "walking pad"))
        }
        if level >= .intermediate && top >= p.mph + 0.9 {
            segs.append(WalkSegment(phase: .brisk, title: "Power finish", seconds: 120, cadence: p.brisk + 5,
                                    cue: "Fastest walk you can hold with good form.", symbol: "figure.walk.treadmill",
                                    speedMph: mph(p.mph + 0.9), device: "walking pad"))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 180, cadence: p.easy - 5,
                                cue: "Slow it down. Step off only once the belt stops.", symbol: "figure.walk.treadmill",
                                speedMph: mph(p.mph - 0.8), device: "walking pad"))
        return WalkProgram(id: "walkingpad", name: "Walking pad intervals", tagline: "Speed changes called out for you. No incline needed.",
                           symbol: "figure.walk.treadmill", segments: segs, indoor: true)
    }

    /// Short easy jogs between walking, for a treadmill or walking pad that goes fast enough.
    static func walkJog(_ level: ExperienceLevel, maxMph: Double, device: String) -> WalkProgram {
        let p = pace(for: level)
        let jog = min(maxMph, level >= .intermediate ? 5.0 : 4.5)
        let jogSeconds = level == .novice ? 30 : level == .intermediate ? 60 : 90
        let rounds = level == .novice ? 6 : 8
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 300, cadence: p.easy, cue: "Brisk walk to warm up.",
                                symbol: "figure.walk.treadmill", speedMph: p.mph - 0.3, device: device)]
        for r in 1...rounds {
            segs.append(WalkSegment(phase: .move, title: "Jog \(r) of \(rounds)", seconds: jogSeconds,
                                    cue: "Easy jog. Short steps, land softly, relaxed shoulders.", symbol: "figure.run",
                                    speedMph: jog, device: device, met: 7.0))
            segs.append(WalkSegment(phase: .easy, title: "Walk \(r) of \(rounds)", seconds: 120, cadence: p.steady,
                                    cue: "Walk and recover.", symbol: "figure.walk.treadmill", speedMph: p.mph, device: device))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 180, cadence: p.easy - 5, cue: "Easy walk.",
                                symbol: "figure.walk.treadmill", speedMph: p.mph - 0.6, device: device))
        return WalkProgram(id: "walkjog", name: "Walk-jog intervals", tagline: "Short, easy jogs between walking. A gentle first step toward running.",
                           symbol: "figure.run", segments: segs, indoor: true)
    }

    /// Intervals for a bike, rower, elliptical or stair climber.
    static func machine(_ kind: EquipmentKind, _ level: ExperienceLevel) -> WalkProgram {
        let rounds = [ExperienceLevel.completeBeginner: 3, .novice: 4, .intermediate: 5, .advanced: 6][level] ?? 4
        let info: (id: String, name: String, tagline: String, symbol: String, work: Int, rest: Int, warm: String, push: String, easy: String,
                   hardMET: Double, easyMET: Double, activity: HKWorkoutActivityType)
        switch kind {
        case .rower:
            info = ("rower", "Rowing intervals", "Full-body, low-impact. Strong strokes, then easy ones.", "figure.indoor.rower", 90, 90,
                    "Easy rowing, about 20 strokes a minute. Legs, then lean back, then arms.",
                    "Strong strokes, 24 to 26 a minute. Drive with your legs, keep your back tall.",
                    "Light, slow strokes. Breathe.", 7.0, 4.5, .rowing)
        case .elliptical:
            info = ("elliptical", "Elliptical intervals", "Low-impact pushes with easy recoveries.", "figure.elliptical", 180, 120,
                    "Easy pace, light resistance. Stand tall and use the handles.",
                    "Add resistance or speed. Breathing hard but in control.",
                    "Back to easy. Keep your feet moving.", 6.0, 4.0, .elliptical)
        case .stairClimber:
            info = ("stairs", "Stair climber intervals", "Short climbs that build your legs and lungs.", "figure.stair.stepper", 90, 90,
                    "Slow, steady steps. Light grip on the rails.",
                    "Speed up the steps. Whole foot on each step, chest up.",
                    "Slow way down and catch your breath.", 8.0, 4.5, .stairClimbing)
        default:
            info = ("bike", "Bike intervals", "Easy on the joints. Pushes with more resistance, then easy spins.", "figure.indoor.cycle", 120, 120,
                    "Easy spin with light resistance.",
                    "Add resistance and pedal about 80 to 90 RPM. Breathing hard but in control.",
                    "Drop the resistance. Easy spin.", 7.0, 4.0, .cycling)
        }
        var segs = [WalkSegment(phase: .warmup, title: "Warm up", seconds: 240, cue: info.warm, symbol: info.symbol, met: info.easyMET)]
        for r in 1...rounds {
            segs.append(WalkSegment(phase: .move, title: "Push \(r) of \(rounds)", seconds: info.work, cue: info.push,
                                    symbol: info.symbol, met: info.hardMET))
            segs.append(WalkSegment(phase: .easy, title: "Easy \(r) of \(rounds)", seconds: info.rest, cue: info.easy,
                                    symbol: info.symbol, met: info.easyMET))
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Cool down", seconds: 180, cue: "Ease off completely and let your breathing settle.",
                                symbol: info.symbol, met: info.easyMET))
        return WalkProgram(id: info.id, name: info.name, tagline: info.tagline, symbol: info.symbol, segments: segs,
                           usesMetronome: false, activity: info.activity, tracksSteps: false, indoor: true)
    }

    static func indoor(_ level: ExperienceLevel) -> WalkProgram {
        let p = pace(for: level)
        let moves: [(String, String, String)] = [
            ("March in place", "Lift your knees to a comfortable height and swing your arms.", "figure.walk"),
            ("Step touch", "Step side to side, bringing your feet together each time.", "figure.step.training"),
            ("Knee lifts", "Lift one knee at a time toward your hands.", "figure.strengthtraining.functional"),
            ("Heel digs", "Tap one heel forward, then the other, arms pushing forward.", "figure.cooldown"),
            ("Side steps", "Two steps right, two steps left. Stay light on your feet.", "figure.walk.motion"),
            ("March and reach", "March while reaching your arms overhead, one at a time.", "figure.arms.open"),
        ]
        let circuits = level <= .novice ? 2 : 3
        var segs = [WalkSegment(phase: .warmup, title: "Easy march", seconds: 120, cadence: p.easy, cue: "Start gently.", symbol: "figure.walk")]
        for c in 0..<circuits {
            for m in moves {
                segs.append(WalkSegment(phase: .move, title: m.0, seconds: c == 0 ? 75 : 60, cadence: p.steady, cue: m.1, symbol: m.2))
            }
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Slow march", seconds: 90, cadence: p.easy - 10, cue: "Slow it down and breathe.", symbol: "figure.walk"))
        return WalkProgram(id: "indoor", name: "Indoor walk", tagline: "Low-impact moves in your living room. No jumping.",
                           symbol: "house", segments: segs, indoor: true)
    }

    static func chair(_ level: ExperienceLevel) -> WalkProgram {
        let moves: [(String, String)] = [
            ("Seated march", "Sit tall at the front of the chair. Lift your knees one at a time and swing your arms."),
            ("Arm swings", "Swing your arms like you're walking fast."),
            ("Toe taps", "Tap your toes on the floor, alternating feet, as fast as feels comfortable."),
            ("Heel raises", "Lift both heels, then lower. Keep a steady rhythm."),
            ("Knee lift and reach", "Lift one knee and reach the opposite arm up."),
            ("Seated jacks", "Open your arms and feet out to the sides, then back in."),
        ]
        let circuits = level <= .novice ? 2 : 3
        var segs = [WalkSegment(phase: .warmup, title: "Settle in", seconds: 60, cadence: 80, cue: "Sit tall, feet flat, hands on your thighs.", symbol: "chair")]
        for c in 0..<circuits {
            for m in moves {
                segs.append(WalkSegment(phase: .move, title: m.0, seconds: c == 0 ? 60 : 50, cadence: 100, cue: m.1, symbol: "chair.fill"))
            }
            if c < circuits - 1 {
                segs.append(WalkSegment(phase: .easy, title: "Breather", seconds: 45, cadence: 0, cue: "Rest your hands on your thighs and breathe.", symbol: "chair"))
            }
        }
        segs.append(WalkSegment(phase: .cooldown, title: "Slow breathing", seconds: 60, cadence: 0, cue: "Breathe in for four, out for six.", symbol: "wind"))
        return WalkProgram(id: "chair", name: "Chair walk", tagline: "Seated cardio for sore joints or balance concerns.",
                           symbol: "chair", segments: segs, activity: .mixedCardio, tracksSteps: false, indoor: true)
    }

    static func mindful(_ level: ExperienceLevel) -> WalkProgram {
        let segs = [
            WalkSegment(phase: .mindful, title: "Arrive", seconds: 120, cadence: 80, cue: "Walk slowly. Notice your feet touching the ground."),
            WalkSegment(phase: .mindful, title: "Breathe with your steps", seconds: 180, cadence: 85, cue: "Breathe in for three steps, out for three steps."),
            WalkSegment(phase: .mindful, title: "Tall and loose", seconds: 180, cadence: 85, cue: "Lengthen through the top of your head. Let your shoulders drop."),
            WalkSegment(phase: .mindful, title: "Notice", seconds: 180, cadence: 85, cue: "Name three things you can hear, and two you can see."),
            WalkSegment(phase: .mindful, title: "Slow flow", seconds: 180, cadence: 75, cue: "Make each step slow and smooth, rolling heel to toe."),
            WalkSegment(phase: .cooldown, title: "Settle", seconds: 120, cadence: 70, cue: "Breathe in for four, out for six."),
        ]
        return WalkProgram(id: "mindful", name: "Mindful walk", tagline: "Slow, Tai Chi–inspired walking with breathing cues.",
                           symbol: "leaf", segments: segs, usesMetronome: false, calm: true)
    }

    /// Any cardio activity or sport: optional time goal, recorded as that activity type.
    static func activity(name: String, symbol: String, type: HKWorkoutActivityType, indoor: Bool,
                         tracksSteps: Bool, met: Double, minutes: Int?) -> WalkProgram {
        let seconds = (minutes ?? 240) * 60
        let seg = WalkSegment(phase: .active, title: name, seconds: seconds, cadence: 0, cue: "", symbol: symbol, met: met)
        return WalkProgram(id: "activity-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))", name: name,
                           tagline: "", symbol: symbol, segments: [seg], usesMetronome: false, isOpenEnded: minutes == nil,
                           activity: type, tracksSteps: tracksSteps, indoor: indoor)
    }

    static func free() -> WalkProgram {
        WalkProgram(id: "free", name: "Free walk", tagline: "No plan. Just track your steps and time.", symbol: "figure.walk",
                    segments: [WalkSegment(phase: .free, title: "Walk", seconds: 4 * 3600, cadence: 0, cue: "")],
                    usesMetronome: false, isOpenEnded: true)
    }

    /// Speed text in her units.
    static func speedText(_ mph: Double, metric: Bool) -> String {
        metric ? "\((mph * 1.609).formatted(.number.precision(.fractionLength(1)))) km/h" : "\(mph.formatted(.number.precision(.fractionLength(1)))) mph"
    }
}
