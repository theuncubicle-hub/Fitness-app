import Foundation

// MARK: - Plan documents (stored as JSON in StoredDoc "plan")

struct PlanItem: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var pattern: Pattern
    var exerciseID: String
    var sets: Int
    var repLow: Int
    var repHigh: Int
    var rest: Int
    /// Working weight in kg (per hand for dumbbells). 0 for bodyweight, bands, timed and cardio.
    var weightKg: Double
    var why: String
    var weightTip: String
    var strikes: Int = 0
    var lastChange: String?
}

struct PlanDay: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String
    var focus: String
    var why: String
    var items: [PlanItem]
    /// "strength" or "active" (cardio and mobility day)
    var kind: String = "strength"
    var isActive: Bool { kind == "active" }
}

struct CoachNote: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var title: String
    var body: String
    var kind: String
}

struct TrainingPlan: Codable, Hashable {
    var name: String
    var createdAt = Date()
    var level: ExperienceLevel
    var goal: PrimaryGoal
    var daysPerWeek: Int
    var sessionMinutes: Int
    var equipmentProfileID: UUID?
    var summary: String
    var days: [PlanDay]
    var nextDayIndex = 0
    var completedWorkouts = 0
    var notes: [CoachNote] = []

    static let storeKey = "plan"

    var nextDay: PlanDay? { days.isEmpty ? nil : days[nextDayIndex % days.count] }

    mutating func addNote(_ title: String, _ body: String, kind: String) {
        notes.insert(CoachNote(title: title, body: body, kind: kind), at: 0)
        if notes.count > 40 { notes.removeLast(notes.count - 40) }
    }
}

// MARK: - Inputs

struct CoachInput {
    var sex: Sex
    var age: Int
    var weightKg: Double
    var metric: Bool
    var assessment: Assessment
    var equipment: Set<String>
    var equipmentName: String
    var dumbbellMaxKg: Double
    var owned = OwnedWeights()

    var level: ExperienceLevel { assessment.level }

    /// Exercise tags to steer around, based on her answers.
    var excludedTags: Set<String> {
        let a = assessment
        var out = Set<String>()
        if a.limitations.contains(.knees) || a.avoid.contains(.deepKneeBend) || a.squat == .hard { out.insert("kneeStress") }
        if a.limitations.contains(.lowerBack) || a.avoid.contains(.heavyLifting) { out.formUnion(["backStress", "heavySpinal"]) }
        if a.limitations.contains(.shoulders) { out.formUnion(["shoulderStress", "overhead"]) }
        if a.avoid.contains(.overhead) { out.insert("overhead") }
        if a.limitations.contains(.wrists) { out.insert("wristLoad") }
        if a.avoid.contains(.floorWork) { out.insert("floorWork") }
        if a.avoid.contains(.jumping) || a.lowImpact || age >= 65 { out.insert("highImpact") }
        if a.balance == .hard || a.avoid.contains(.balanceWork) { out.insert("balance") }
        if age >= 65 && level <= .novice { out.insert("heavySpinal") }
        if a.pregnantOrPostpartum { out.formUnion(["highImpact", "heavySpinal", "floorWork"]) }
        return out
    }

    /// Flexibility-move "avoid" tags that apply to her.
    var excludedMoveTags: Set<String> {
        let a = assessment
        var out = Set<String>()
        for l in a.limitations {
            switch l {
            case .knees: out.insert("knees")
            case .wrists: out.insert("wrists")
            case .lowerBack: out.insert("lowerBack")
            case .shoulders: out.insert("shoulders")
            case .neck: out.insert("neck")
            case .hips: break
            }
        }
        if a.avoid.contains(.floorWork) { out.insert("floor") }
        if a.avoid.contains(.balanceWork) || a.balance == .hard { out.insert("balance") }
        if a.pregnantOrPostpartum { out.insert("pregnancy") }
        return out
    }
}

// MARK: - Engine

enum ProgramEngine {
    private static var lib: CoachLibrary { .shared }

    // MARK: Plan generation

    static func makePlan(_ input: CoachInput, profileID: UUID?, templates custom: [DayTemplate]? = nil) -> TrainingPlan {
        var a = input.assessment
        if a.pregnantOrPostpartum { a.level = min(a.level, .novice) }
        var input = input
        input.assessment = a
        let days = custom?.count ?? min(6, max(2, a.targetDays))
        let templates = custom ?? dayTemplates(level: a.level, days: days, goal: a.goal, targeted: a.usesTargetedSplit)
        var planDays: [PlanDay] = []
        for t in templates {
            var used = Set<String>()
            var items: [PlanItem] = []
            if t.kind == "active" {
                if let cardio = pick(.conditioning, input: input, avoid: used) {
                    items.append(makeItem(cardio, input: input, conditioningMinutes: 20))
                }
                planDays.append(PlanDay(name: t.name, focus: t.focus,
                                        why: "A lighter day keeps you moving without tiring the muscles you trained. Add the guided stretch or yoga session afterward.",
                                        items: items, kind: "active"))
                continue
            }
            for pattern in t.patterns {
                // If nothing fits this slot with her equipment, train a related movement instead.
                let options = [pattern] + (fallbackPattern[pattern].map { [$0] } ?? [])
                guard let ex = options.lazy.compactMap({ pick($0, input: input, avoid: used) }).first(where: { !used.contains($0.id) })
                else { continue }
                used.insert(ex.id)
                items.append(makeItem(ex, input: input))
            }
            if a.has(.loseWeight) || a.has(.endurance), let cardio = pick(.conditioning, input: input, avoid: used) {
                items.append(makeItem(cardio, input: input, conditioningMinutes: a.has(.endurance) ? 15 : 12))
            }
            items = fit(items, minutes: a.sessionMinutes)
            planDays.append(PlanDay(name: t.name, focus: t.focus, why: dayWhy(t.focus, level: a.level), items: items))
        }
        return TrainingPlan(name: planName(level: a.level, days: days, templates: templates), level: a.level, goal: a.goal,
                            daysPerWeek: days, sessionMinutes: a.sessionMinutes, equipmentProfileID: profileID,
                            summary: summary(input, days: days, templates: templates), days: planDays)
    }

    static let fallbackPattern: [Pattern: Pattern] = [
        .vPush: .hPush, .vPull: .hPull, .hPull: .rearDelt, .kneeCurl: .hinge, .kneeExt: .lunge, .glute: .hinge,
        .lateralDelt: .vPush, .rearDelt: .hPull, .biceps: .hPull, .triceps: .hPush, .lunge: .squat,
    ]

    struct DayTemplate { let name: String; let focus: String; let patterns: [Pattern]; var kind = "strength" }

    static func dayTemplates(level: ExperienceLevel, days: Int, goal: PrimaryGoal, targeted: Bool = false) -> [DayTemplate] {
        // Her requested 3-day split: Whole body, Arms/chest/back, Legs/glutes. Abs and core are optional add-ons.
        if targeted && days == 3 && level != .advanced {
            let more = level == .intermediate
            return [
                DayTemplate(name: "Day A", focus: "Whole body", patterns: [.squat, .hPush, .hPull, .hinge, .core]),
                DayTemplate(name: "Day B", focus: "Arms, chest & back",
                            patterns: [.hPush, .hPull, .vPush, .vPull, .biceps, .triceps] + (more ? [.rearDelt] : [])),
                DayTemplate(name: "Day C", focus: "Legs & glutes",
                            patterns: [.squat, .hinge, .glute, .lunge, .kneeCurl] + (more ? [.calves] : [])),
            ]
        }
        let fullA = DayTemplate(name: "Day A", focus: "Full body", patterns: [.squat, .hPush, .hPull, .hinge, .core])
        let fullB = DayTemplate(name: "Day B", focus: "Full body", patterns: [.hinge, .vPull, .vPush, .lunge, .core])
        let fullC = DayTemplate(name: "Day C", focus: "Full body", patterns: [.lunge, .hPush, .vPull, .squat, .core])
        let active = DayTemplate(name: "Active day", focus: "Cardio and mobility", patterns: [], kind: "active")
        let upperA = DayTemplate(name: "Upper A", focus: "Upper body", patterns: [.hPush, .hPull, .vPush, .vPull, .biceps, .triceps])
        let lowerA = DayTemplate(name: "Lower A", focus: "Lower body", patterns: [.squat, .hinge, .lunge, .kneeCurl, .calves, .core])
        let upperB = DayTemplate(name: "Upper B", focus: "Upper body", patterns: [.vPush, .vPull, .hPush, .hPull, .lateralDelt, .rearDelt])
        let lowerB = DayTemplate(name: "Lower B", focus: "Lower body", patterns: [.hinge, .squat, .glute, .kneeExt, .core, .calves])
        let push = DayTemplate(name: "Push", focus: "Chest, shoulders, triceps", patterns: [.hPush, .vPush, .hPush, .lateralDelt, .triceps])
        let pull = DayTemplate(name: "Pull", focus: "Back and biceps", patterns: [.vPull, .hPull, .hPull, .rearDelt, .biceps])
        let legs = DayTemplate(name: "Legs", focus: "Lower body", patterns: [.squat, .hinge, .lunge, .kneeCurl, .calves, .core])

        func withAccessories(_ d: DayTemplate, _ extra: [Pattern]) -> DayTemplate {
            DayTemplate(name: d.name, focus: d.focus, patterns: d.patterns + extra, kind: d.kind)
        }

        switch level {
        case .completeBeginner, .novice:
            let novice = level == .novice
            let a = novice ? withAccessories(fullA, [.biceps]) : fullA
            let b = novice ? withAccessories(fullB, [.triceps]) : fullB
            let c = novice ? withAccessories(fullC, [.rearDelt]) : fullC
            switch days {
            case ...2: return [a, b]
            case 3: return [a, b, c]
            case 4: return [a, b, c, active]
            default:
                let yoga = DayTemplate(name: "Recovery day", focus: "Yoga and walking", patterns: [], kind: "active")
                return days == 5 ? [a, b, active, c, yoga] : [a, b, active, c, a, yoga]
            }
        case .intermediate:
            switch days {
            case ...2: return [withAccessories(fullA, [.biceps, .lateralDelt]), withAccessories(fullB, [.triceps, .rearDelt])]
            case 3: return [withAccessories(fullA, [.biceps]), withAccessories(fullB, [.triceps]), withAccessories(fullC, [.lateralDelt])]
            case 4: return [upperA, lowerA, upperB, lowerB]
            case 5: return [upperA, lowerA, active, upperB, lowerB]
            default: return [push, pull, legs, push, pull, legs]
            }
        case .advanced:
            switch days {
            case ...2: return [withAccessories(fullA, [.biceps, .lateralDelt]), withAccessories(fullB, [.triceps, .rearDelt])]
            case 3: return [push, pull, legs]
            case 4: return [upperA, lowerA, upperB, lowerB]
            case 5: return [push, pull, legs, upperA, lowerB]
            default: return [push, pull, legs, push, pull, legs]
            }
        }
    }

    /// Best exercise for a movement slot, given her equipment, level and limitations.
    static func pick(_ pattern: Pattern, input: CoachInput, avoid: Set<String> = [], excluding: Set<String> = []) -> CoachExercise? {
        ranked(pattern, input: input, avoid: avoid, excluding: excluding).first
    }

    static func ranked(_ pattern: Pattern, input: CoachInput, avoid: Set<String> = [], excluding: Set<String> = []) -> [CoachExercise] {
        let level = input.level.rawValue
        let available = input.equipment.union([""])
        let base = lib.exercises.filter { $0.pattern == pattern && !excluding.contains($0.id) && $0.isAvailable(with: available) }
        let dislikes = input.assessment.dislikedNote.lowercased()
        let excluded = input.excludedTags
        var candidates = base.filter { $0.level <= level && excluded.isDisjoint(with: $0.tags) }
        // Nothing safe fits: allow one level up, then relax limitations rather than leave a hole.
        if candidates.isEmpty { candidates = base.filter { $0.level <= level + 1 && excluded.isDisjoint(with: $0.tags) } }
        if candidates.isEmpty { candidates = base.filter { $0.level <= level } }

        func score(_ e: CoachExercise) -> Double {
            var s = 0.0
            if level <= 2 {
                s += Double(e.stab) * 2
                if input.assessment.place == .gym || input.assessment.place == .both { s += e.load == .machine || e.load == .cable ? 1 : 0 }
            } else {
                let capacity: Double
                switch e.load {
                case .barbell: capacity = 3
                case .machine, .dumbbell, .cable, .single: capacity = 2
                default: capacity = 1
                }
                s += capacity * 2
                if input.assessment.goal == .strength { s += capacity }
            }
            if input.age >= 60 { s += Double(e.stab) }
            if e.load == .bodyweight && e.next != nil && level >= 3 { s -= 3 }
            if avoid.contains(e.id) { s -= 50 }
            if let info = ExerciseLibrary.shared.exercise(e.id), dislikes.contains(info.name.lowercased()) { s -= 20 }
            return s
        }
        return candidates.sorted { score($0) > score($1) }
    }

    static func prescription(_ e: CoachExercise, input: CoachInput) -> (sets: Int, low: Int, high: Int, rest: Int) {
        let level = input.level
        let goal = input.assessment.goal
        if e.load == .cardio { return (1, 10, 15, 0) }
        if e.isTimed {
            switch level {
            case .completeBeginner: return (2, 20, 30, 45)
            case .novice: return (3, 30, 45, 45)
            default: return (3, 40, 60, 45)
            }
        }
        var sets: Int
        switch level {
        case .completeBeginner: sets = 2
        case .novice: sets = e.isCompound ? 3 : 2
        case .intermediate: sets = 3
        case .advanced: sets = e.isCompound ? 4 : 3
        }
        var low: Int, high: Int, rest: Int
        switch goal {
        case .strength:
            if e.isCompound { (low, high, rest) = level <= .novice ? (6, 8, 120) : (4, 6, 180) } else { (low, high, rest) = (8, 12, 75) }
        case .buildMuscle, .recomposition:
            (low, high, rest) = e.isCompound ? (8, 12, 90) : (10, 15, 60)
        case .endurance:
            (low, high, rest) = e.isCompound ? (12, 15, 45) : (15, 20, 30)
        default:
            (low, high, rest) = e.isCompound ? (8, 12, 75) : (12, 15, 60)
        }
        if input.age >= 60 && level <= .novice && e.isCompound { (low, high, rest) = (10, 12, 90) }
        if e.load == .bodyweight && level <= .novice { (low, high) = (max(low, 8), max(high, 12)) }
        if input.assessment.pregnantOrPostpartum { sets = min(sets, 2); rest = max(rest, 90) }
        return (sets, low, high, rest)
    }

    static func makeItem(_ e: CoachExercise, input: CoachInput, conditioningMinutes: Int? = nil) -> PlanItem {
        var p = prescription(e, input: input)
        if let minutes = conditioningMinutes { p = (1, minutes, minutes + 5, 0) }
        let weight = startingWeight(e, input: input)
        return PlanItem(pattern: e.pattern, exerciseID: e.id, sets: p.sets, repLow: p.low, repHigh: p.high, rest: p.rest,
                        weightKg: weight, why: itemWhy(e, input: input, sets: p.sets, low: p.low, high: p.high, rest: p.rest),
                        weightTip: weightTip(e, input: input, weightKg: weight))
    }

    // MARK: Weights

    static func startingWeight(_ e: CoachExercise, input: CoachInput) -> Double {
        guard e.load.usesWeight, let start = e.start, start.count == 2 else { return 0 }
        let fraction = input.sex == .female ? start[0] : start[1]
        let levelFactor: Double
        switch input.level {
        case .completeBeginner: levelFactor = 0.75
        case .novice: levelFactor = 1.0
        case .intermediate: levelFactor = 1.35
        case .advanced: levelFactor = 1.7
        }
        var ageFactor = 1.0
        if input.age >= 70 { ageFactor = 0.7 } else if input.age >= 60 { ageFactor = 0.8 } else if input.age >= 50 { ageFactor = 0.9 }
        var kg = input.weightKg * fraction * levelFactor * ageFactor
        if input.assessment.goal == .endurance { kg *= 0.85 }
        if input.assessment.pregnantOrPostpartum { kg *= 0.7 }
        let floor = e.load == .barbell ? 20.0 : (input.metric ? 2.0 : 5 / Units.lbPerKg)
        kg = max(floor, kg)
        if (e.load == .dumbbell || e.load == .single) && input.dumbbellMaxKg > 0 { kg = min(kg, input.dumbbellMaxKg) }
        if input.owned.options(for: e) != nil { return input.owned.snapDown(kg, for: e) }
        return roundDown(kg, step: step(for: e, metric: input.metric))
    }

    /// Smallest sensible jump for the equipment, in kg.
    static func step(for e: CoachExercise, metric: Bool) -> Double {
        switch e.load {
        case .dumbbell, .single: return metric ? 2 : 5 / Units.lbPerKg
        default: return metric ? 2.5 : 5 / Units.lbPerKg
        }
    }

    static func increment(for e: CoachExercise, metric: Bool) -> Double {
        let lowerHeavy = e.pattern.isLower && (e.load == .machine || e.load == .barbell)
        if lowerHeavy { return metric ? 5 : 10 / Units.lbPerKg }
        return step(for: e, metric: metric)
    }

    static func roundDown(_ kg: Double, step: Double) -> Double {
        guard step > 0 else { return kg }
        return max(step, (kg / step + 0.001).rounded(.down) * step)
    }

    // MARK: Explanations

    static func itemWhy(_ e: CoachExercise, input: CoachInput, sets: Int, low: Int, high: Int, rest: Int) -> String {
        var parts: [String] = [e.why]
        if e.load == .cardio {
            parts.append("Go at a pace where you can still talk in short sentences.")
            return parts.joined(separator: " ")
        }
        if input.level <= .novice && e.stab >= 3 && (e.load == .machine || e.load == .cable) {
            parts.append("This version uses a machine that guides the movement, so you can focus on good form.")
        } else if e.load == .bodyweight || e.load == .timed {
            parts.append("It needs no equipment.")
        } else {
            parts.append("It fits the equipment you have at \(input.equipmentName).")
        }
        if !input.excludedTags.isDisjoint(with: lib.exercises.filter { $0.pattern == e.pattern }.flatMap(\.tags)) {
            parts.append("We picked an option that's easier on the areas you told us to protect.")
        }
        let unit = e.isTimed ? "seconds" : "reps"
        if input.level == .completeBeginner {
            parts.append("\(sets) sets of \(low)–\(high) \(unit) is plenty while you learn the movement.")
        } else {
            switch input.assessment.goal {
            case .strength: parts.append("\(sets) sets of \(low)–\(high) \(unit): fewer, heavier reps build strength.")
            case .buildMuscle, .recomposition: parts.append("\(sets) sets of \(low)–\(high) \(unit) is the range that builds muscle best.")
            case .endurance: parts.append("\(sets) sets of \(low)–\(high) \(unit): higher reps build endurance.")
            default: parts.append("\(sets) sets of \(low)–\(high) \(unit) builds strength without wearing you out.")
            }
        }
        if rest > 0 { parts.append("Rest \(TimeInterval(rest).clock) between sets so every set stays clean.") }
        return parts.joined(separator: " ")
    }

    static func weightTip(_ e: CoachExercise, input: CoachInput, weightKg: Double) -> String {
        switch e.load {
        case .bodyweight: return "Use your body weight. If \(input.level <= .novice ? "the reps" : "it") gets easy, the coach will suggest a harder version."
        case .timed: return "Hold with good form. Stop early if your form breaks; that still counts."
        case .band: return "Start with a light band. You should finish each set feeling you could do 2–3 more reps."
        case .cardio: return "Start easy for 2–3 minutes, then settle into a steady pace."
        default:
            let w = Units.weight(weightKg, metric: input.metric, decimals: 0)
            let hand = e.load.perHand ? " in each hand" : ""
            var tip = "Start around \(w)\(hand). Pick a weight where the last 2–3 reps feel hard but your form stays clean."
            if input.level == .completeBeginner {
                tip += " Do one easy practice set first. If it's too light, go up a little; if your form slips, go down."
            } else {
                tip += " Too easy? Go up next set."
            }
            if e.load == .machine { tip += " Machines vary, so treat the number as a starting point." }
            return tip
        }
    }

    static func dayWhy(_ focus: String, level: ExperienceLevel) -> String {
        switch focus {
        case "Full body":
            return level <= .novice
                ? "Training your whole body each session lets you practice every movement often and recover between days."
                : "Full-body sessions hit every muscle more than once a week, great when you train 2–3 days."
        case "Upper body": return "Upper days focus on your chest, back, shoulders and arms so your legs can recover."
        case "Lower body": return "Lower days focus on your legs, glutes and core while your upper body rests."
        default: return "Splitting muscles across days lets you do more for each one while the others recover."
        }
    }

    static func planName(level: ExperienceLevel, days: Int, templates: [DayTemplate]) -> String {
        let names = Set(templates.map(\.focus))
        if names.contains("Upper body") { return "Upper/lower split, \(days) days" }
        if names.contains("Back and biceps") { return "Push/pull/legs, \(days) days" }
        return level == .completeBeginner ? "Foundations, \(days) days" : "Full body, \(days) days"
    }

    static func summary(_ input: CoachInput, days: Int, templates: [DayTemplate]) -> String {
        let a = input.assessment
        var s = "Because you're a \(a.level.label.lowercased()) who can train \(days) days a week and wants to \(a.goal.label.lowercased()), "
        let names = Set(templates.map(\.focus))
        if names.contains("Upper body") {
            s += "you're on an upper/lower split: each muscle gets two focused sessions a week."
        } else if names.contains("Back and biceps") {
            s += "you're on push/pull/legs: lots of focused volume for each muscle group."
        } else {
            s += "you're starting with full-body sessions so you practice every key movement often."
        }
        if a.level == .completeBeginner {
            s += " The first two weeks are about learning the movements, not lifting heavy. Each exercise shows you how to set it up and what good form looks like."
        }
        if templates.contains(where: { $0.kind == "active" }) { s += " Lighter cardio and mobility days help you recover." }
        if a.goal == .recomposition { s += " Strength work comes first so you build muscle while a small calorie cut trims fat." }
        if [.loseWeight].contains(a.goal) { s += " Short cardio finishers add to your calorie burn; strength work protects your muscle while you lose fat." }
        if input.age >= 60 { s += " Moves are chosen for strength, balance and staying independent." }
        if a.lifeStage.isMenopausal || a.boneHealth { s += " Regular strength training also supports bone and muscle health." }
        if a.pregnantOrPostpartum { s += " Volume is kept gentle. Please check with your doctor or midwife before starting." }
        return s
    }

    /// Trims accessories (then extra compounds) so the session fits her time.
    static func fit(_ items: [PlanItem], minutes: Int) -> [PlanItem] {
        var out = items
        func duration(_ list: [PlanItem]) -> Int {
            list.reduce(300) { total, item in
                if item.pattern == .conditioning { return total + item.repLow * 60 }
                let work = CoachLibrary.shared.exercise(item.exerciseID)?.isTimed == true ? item.repHigh : 40
                return total + item.sets * (work + item.rest) + 60
            }
        }
        let budget = minutes * 60
        while duration(out) > budget, out.count > 3 {
            if let i = out.lastIndex(where: { CoachLibrary.shared.exercise($0.exerciseID)?.isCompound == false && $0.pattern != .core }) {
                out.remove(at: i)
            } else if let i = out.lastIndex(where: { $0.pattern == .conditioning }) {
                out[i].repLow = max(8, out[i].repLow - 4)
                out[i].repHigh = out[i].repLow + 5
                if duration(out) > budget { out.remove(at: i) }
            } else {
                out.removeLast()
            }
        }
        return out
    }

    // MARK: Equipment changes

    struct Swap: Identifiable, Hashable {
        var id: String { dayID + itemID }
        let dayID: String
        let itemID: String
        let from: String
        let to: String
    }

    /// Replaces only the exercises she can no longer do with the new equipment.
    static func adapt(_ plan: inout TrainingPlan, input: CoachInput) -> [Swap] {
        var swaps: [Swap] = []
        for d in plan.days.indices {
            let ids = Set(plan.days[d].items.map(\.exerciseID))
            for i in plan.days[d].items.indices {
                let item = plan.days[d].items[i]
                guard let current = lib.exercise(item.exerciseID) else { continue }
                if current.isAvailable(with: input.equipment.union([""])) { continue }
                guard let replacement = pick(item.pattern, input: input, avoid: ids) else { continue }
                var new = makeItem(replacement, input: input,
                                   conditioningMinutes: item.pattern == .conditioning ? item.repLow : nil)
                new.id = item.id
                plan.days[d].items[i] = new
                swaps.append(Swap(dayID: plan.days[d].id, itemID: item.id, from: name(current.id), to: name(replacement.id)))
            }
        }
        if !swaps.isEmpty {
            let list = swaps.prefix(4).map { "\($0.from) → \($0.to)" }.joined(separator: ", ")
            plan.addNote("Plan updated for your equipment", "Swapped \(list). Everything else stays the same, including your progress.", kind: "equipment")
        }
        return swaps
    }

    /// Better options that just became possible (e.g. she added a cable machine). Not applied automatically.
    static func upgrades(_ plan: TrainingPlan, input: CoachInput, previous: Set<String>) -> [Swap] {
        var out: [Swap] = []
        for day in plan.days {
            let ids = Set(day.items.map(\.exerciseID))
            for item in day.items where item.pattern != .conditioning {
                guard let best = pick(item.pattern, input: input, avoid: ids.subtracting([item.exerciseID])),
                      best.id != item.exerciseID,
                      !best.isAvailable(with: previous.union([""])) else { continue }
                out.append(Swap(dayID: day.id, itemID: item.id, from: name(item.exerciseID), to: name(best.id)))
            }
        }
        return out
    }

    static func apply(_ swap: Swap, to plan: inout TrainingPlan, input: CoachInput) {
        guard let d = plan.days.firstIndex(where: { $0.id == swap.dayID }),
              let i = plan.days[d].items.firstIndex(where: { $0.id == swap.itemID }),
              let target = lib.exercises.first(where: { name($0.id) == swap.to }) else { return }
        var new = makeItem(target, input: input)
        new.id = swap.itemID
        plan.days[d].items[i] = new
    }

    static func name(_ id: String) -> String { ExerciseLibrary.shared.exercise(id)?.name ?? id }

    // MARK: Warm-ups and cool-downs

    static func warmUp(for day: PlanDay, input: CoachInput) -> [FlexMove] {
        warmUp(patterns: Set(day.items.map(\.pattern)), input: input)
    }

    static func coolDown(for day: PlanDay, input: CoachInput) -> [FlexMove] {
        coolDown(patterns: Set(day.items.map(\.pattern)), input: input)
    }

    static func warmUp(patterns: Set<Pattern>, input: CoachInput) -> [FlexMove] {
        let lower = !patterns.isDisjoint(with: Pattern.allCases.filter(\.isLower))
        let upper = !patterns.isDisjoint(with: Pattern.allCases.filter(\.isUpper))
        var ids = ["march"]
        if lower && upper {
            ids += ["arm-circles", "standing-hip-circles", "cat-stretch-warmup", "bodyweight-squat-warmup", "shoulder-circles", "torso-twists"]
        } else if lower {
            ids += ["standing-hip-circles", "leg-swings", "bodyweight-squat-warmup", "worlds-greatest-stretch", "ankle-circles"]
        } else {
            ids += ["arm-circles", "shoulder-circles", "dynamic-chest-stretch", "band-pull-apart-warmup", "torso-twists"]
        }
        return filterMoves(ids, input: input)
    }

    static func coolDown(patterns: Set<Pattern>, input: CoachInput) -> [FlexMove] {
        let lower = !patterns.isDisjoint(with: Pattern.allCases.filter(\.isLower))
        let upper = !patterns.isDisjoint(with: Pattern.allCases.filter(\.isUpper))
        var ids: [String] = []
        if lower { ids += ["hamstring-stretch", "standing-hip-flexors", "quad-stretch", "calf-stretch-hands-against-wall", "seated-glute"] }
        if upper { ids += ["chest-and-front-of-shoulder-stretch", "upper-back-stretch", "overhead-triceps", "overhead-lat"] }
        if ids.isEmpty { ids = ["hamstring-stretch", "standing-hip-flexors", "upper-back-stretch"] }
        ids.append("box-breathing")
        return filterMoves(ids, input: input)
    }

    static func filterMoves(_ ids: [String], input: CoachInput) -> [FlexMove] {
        let excluded = input.excludedMoveTags
        let hasBands = input.equipment.contains(EquipmentKind.bands.rawValue)
        return ids.compactMap { lib.move($0) }
            .filter { excluded.isDisjoint(with: $0.avoid) }
            .filter { $0.id != "band-pull-apart-warmup" || hasBands }
            .filter { $0.level <= max(1, input.level.rawValue) }
    }

    /// Builds a stretch or yoga session for a focus area and time.
    static func flexSession(minutes: Int, focus: String, yoga: Bool, input: CoachInput) -> [FlexMove] {
        let excluded = input.excludedMoveTags
        let maxLevel = input.level == .completeBeginner ? 1 : 2
        let pool = lib.moves.filter { move in
            let kindOK = yoga ? (move.isYoga || move.kind == "breath") : (move.isStatic || move.isDynamic || move.kind == "breath")
            return kindOK && move.level <= maxLevel && excluded.isDisjoint(with: move.avoid)
        }
        func matches(_ m: FlexMove) -> Bool { focus == "fullBody" || m.focus.contains(focus) || m.focus.contains("fullBody") }
        let openers = pool.filter { ($0.isDynamic || ["mountain", "upward-salute", "cat-cow"].contains($0.id)) && matches($0) }
        let middle = pool.filter { !$0.isDynamic && $0.kind != "breath" && !["corpse", "mountain"].contains($0.id) && matches($0) }
        let closers = pool.filter { $0.kind == "breath" || $0.id == "corpse" || $0.id == "legs-up-wall" }
        var session: [FlexMove] = Array(openers.prefix(2))
        let target = minutes * 60
        func length(_ list: [FlexMove]) -> Int { list.reduce(0) { $0 + $1.seconds * ($1.sides ? 2 : 1) + 10 } }
        let closing = Array(closers.filter { focus == "relax" || $0.kind == "breath" }.prefix(focus == "relax" ? 2 : 1))
        for m in middle where length(session + [m] + closing) <= target && !session.contains(m) {
            session.append(m)
        }
        if length(session + closing) < target / 2 {
            for m in pool where !session.contains(m) && !closing.contains(m) && m.kind != "breath" && length(session + [m] + closing) <= target {
                session.append(m)
            }
        }
        return session + closing
    }
}
