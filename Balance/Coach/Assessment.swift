import Foundation

// Everything the fitness assessment asks. Stored on the phone inside UserProfile.

enum PrimaryGoal: String, Codable, CaseIterable, Identifiable {
    case loseWeight, recomposition, buildMuscle, strength, maintain, generalHealth, endurance, eatingHabits
    var id: String { rawValue }
    var label: String {
        switch self {
        case .loseWeight: return "Lose weight"
        case .recomposition: return "Lose fat and build muscle"
        case .buildMuscle: return "Build muscle"
        case .strength: return "Get stronger"
        case .maintain: return "Maintain my weight"
        case .generalHealth: return "Feel healthier overall"
        case .endurance: return "Improve endurance"
        case .eatingHabits: return "Eat better"
        }
    }
    var symbol: String {
        switch self {
        case .loseWeight: return "arrow.down.right"
        case .recomposition: return "arrow.triangle.2.circlepath"
        case .buildMuscle: return "figure.strengthtraining.traditional"
        case .strength: return "dumbbell"
        case .maintain: return "equal"
        case .generalHealth: return "heart"
        case .endurance: return "figure.run"
        case .eatingHabits: return "fork.knife"
        }
    }
    var detail: String? {
        switch self {
        case .recomposition: return "Turn fat into muscle: a small calorie cut, high protein and strength-focused workouts."
        default: return nil
        }
    }

    /// Goals that pull in opposite directions and can't be picked together.
    func conflicts(with other: PrimaryGoal) -> Bool {
        let weight: Set<PrimaryGoal> = [.loseWeight, .maintain, .recomposition]
        if self != other && weight.contains(self) && weight.contains(other) { return true }
        if (self == .recomposition && other == .buildMuscle) || (self == .buildMuscle && other == .recomposition) { return true }
        return false
    }

    /// Up to three goals: lose weight plus build muscle together means recomposition.
    static func normalized(main: PrimaryGoal, others: [PrimaryGoal]) -> (main: PrimaryGoal, others: [PrimaryGoal]) {
        var all = [main] + others.filter { $0 != main }
        if all.contains(.loseWeight) && all.contains(.buildMuscle) {
            let mainWasPair = main == .loseWeight || main == .buildMuscle
            all.removeAll { $0 == .loseWeight || $0 == .buildMuscle }
            all.insert(.recomposition, at: mainWasPair ? 0 : min(1, all.count))
        }
        var seen: [PrimaryGoal] = []
        for g in all where !seen.contains(g) && seen.count < 3 { seen.append(g) }
        return (seen.first ?? main, Array(seen.dropFirst()))
    }
}

enum ExperienceLevel: Int, Codable, CaseIterable, Identifiable, Comparable {
    case completeBeginner = 1, novice, intermediate, advanced
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .completeBeginner: return "Complete beginner"
        case .novice: return "Novice"
        case .intermediate: return "Intermediate"
        case .advanced: return "Advanced"
        }
    }
    var detail: String {
        switch self {
        case .completeBeginner: return "Little or no exercise experience. You'll get step-by-step demos, equipment help, light starting weights and the basics explained."
        case .novice: return "You know some basic movements. You'll get a structured plan, guidance on when to add weight, and steady coaching."
        case .intermediate: return "You train regularly and know sets, reps and progression. You'll get more volume and a split routine."
        case .advanced: return "You're an experienced lifter. You'll get higher volume, heavier work and more advanced progression."
        }
    }
    static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

enum Comfort: Int, Codable, CaseIterable, Identifiable {
    case notAtAll = 0, alittle, mostly, very
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .notAtAll: return "Not at all"
        case .alittle: return "A little"
        case .mostly: return "Mostly"
        case .very: return "Very"
        }
    }
}

enum Consistency: Int, Codable, CaseIterable, Identifiable {
    case never = 0, underThreeMonths, underYear, oneToThree, overThree
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .never: return "I haven't yet"
        case .underThreeMonths: return "Less than 3 months"
        case .underYear: return "3–12 months"
        case .oneToThree: return "1–3 years"
        case .overThree: return "More than 3 years"
        }
    }
}

enum LastActive: Int, Codable, CaseIterable, Identifiable {
    case now = 0, underSixMonths, underTwoYears, longer, never
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .now: return "I exercise now"
        case .underSixMonths: return "In the last 6 months"
        case .underTwoYears: return "6 months – 2 years ago"
        case .longer: return "More than 2 years ago"
        case .never: return "Never regularly"
        }
    }
}

enum Ability: Int, Codable, CaseIterable, Identifiable {
    case easy = 0, someDifficulty, hard
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .easy: return "Easy"
        case .someDifficulty: return "Some trouble"
        case .hard: return "Hard"
        }
    }
}

enum TrainingType: String, Codable, CaseIterable, Identifiable {
    case strength, cardio, flexibility, mix
    var id: String { rawValue }
    var label: String {
        switch self {
        case .strength: return "Strength"
        case .cardio: return "Cardio"
        case .flexibility: return "Flexibility & yoga"
        case .mix: return "A mix"
        }
    }
}

enum WorkoutPlace: String, Codable, CaseIterable, Identifiable {
    case home, gym, both, outdoors
    var id: String { rawValue }
    var label: String { rawValue == "both" ? "Home and gym" : rawValue.capitalized }
    var symbol: String {
        switch self {
        case .home: return "house"
        case .gym: return "building.2"
        case .both: return "arrow.left.arrow.right"
        case .outdoors: return "tree"
        }
    }
}

enum PreferredTime: String, Codable, CaseIterable, Identifiable {
    case morning, midday, evening, varies
    var id: String { rawValue }
    var label: String { self == .varies ? "It varies" : rawValue.capitalized }
}

/// Body areas or movements to go easy on.
enum Limitation: String, Codable, CaseIterable, Identifiable {
    case knees, hips, lowerBack, shoulders, wrists, neck
    var id: String { rawValue }
    var label: String {
        switch self {
        case .lowerBack: return "Lower back"
        default: return rawValue.capitalized
        }
    }
}

enum AvoidMovement: String, Codable, CaseIterable, Identifiable {
    case overhead, deepKneeBend, floorWork, jumping, heavyLifting, balanceWork
    var id: String { rawValue }
    var label: String {
        switch self {
        case .overhead: return "Lifting overhead"
        case .deepKneeBend: return "Deep knee bending"
        case .floorWork: return "Getting down on the floor"
        case .jumping: return "Jumping or high impact"
        case .heavyLifting: return "Heavy lifting from the floor"
        case .balanceWork: return "Standing on one leg"
        }
    }
}

enum LifeStage: String, Codable, CaseIterable, Identifiable {
    case notApplicable, perimenopause, menopause, postmenopause, preferNot
    var id: String { rawValue }
    var label: String {
        switch self {
        case .notApplicable: return "Doesn't apply"
        case .perimenopause: return "Perimenopause"
        case .menopause: return "Menopause"
        case .postmenopause: return "Postmenopause"
        case .preferNot: return "Prefer not to say"
        }
    }
    var isMenopausal: Bool { self == .perimenopause || self == .menopause || self == .postmenopause }
}

enum Metabolic: String, Codable, CaseIterable, Identifiable {
    case none, prediabetes, insulinResistance, type1, type2
    var id: String { rawValue }
    var label: String {
        switch self {
        case .none: return "None"
        case .prediabetes: return "Prediabetes"
        case .insulinResistance: return "Insulin resistance"
        case .type1: return "Type 1 diabetes"
        case .type2: return "Type 2 diabetes"
        }
    }
    var isDiabetes: Bool { self == .type1 || self == .type2 }
}

enum DietPattern: String, Codable, CaseIterable, Identifiable {
    case omnivore, pescatarian, vegetarian, vegan
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// Whether a meal tagged with `diet` fits this pattern.
    func allows(_ diet: String) -> Bool {
        switch self {
        case .omnivore: return true
        case .pescatarian: return diet != "omni"
        case .vegetarian: return diet == "vegetarian" || diet == "vegan"
        case .vegan: return diet == "vegan"
        }
    }
}

enum Allergen: String, Codable, CaseIterable, Identifiable {
    case dairy, gluten, eggs, nuts, soy, fish, shellfish
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum CookingStyle: String, Codable, CaseIterable, Identifiable {
    case quick, mix, cook
    var id: String { rawValue }
    var label: String {
        switch self {
        case .quick: return "Quick and simple"
        case .mix: return "A mix"
        case .cook: return "I like to cook"
        }
    }
}

enum Budget: String, Codable, CaseIterable, Identifiable {
    case tight, moderate, flexible
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

struct Assessment: Codable, Equatable {
    // Goals
    /// Her main (starred) goal. Drives the plan and calorie target.
    var goal: PrimaryGoal = .generalHealth
    /// Up to two more goals she also cares about. Optional so older saved answers still load.
    var moreGoals: [PrimaryGoal]? = nil
    var trainingTypes: Set<TrainingType> = [.mix]

    // Experience
    var followedProgram = false
    var usedTrainer = false
    var didStrengthTraining = false
    var gymComfort: Comfort = .notAtAll
    var knowsBasicExercises = false
    var usedEquipment = false
    var trackedWorkouts = false
    var consistency: Consistency = .never
    var lastActive: LastActive = .never
    var knowsStartingWeight = false
    var knowsSetsReps = false

    // Schedule and capability
    var currentDays = 0
    var targetDays = 3
    var sessionMinutes = 45
    var preferredTime: PreferredTime = .varies
    var squat: Ability = .easy
    var push: Ability = .easy
    var pull: Ability = .easy
    var balance: Ability = .easy
    var lowImpact = false
    var limitations: Set<Limitation> = []
    var avoid: Set<AvoidMovement> = []
    var injuriesNote = ""
    var dislikedNote = ""

    // Where
    var place: WorkoutPlace = .home
    /// Every place she works out (home, gym, outdoors). Optional so older answers still load.
    var placesRaw: [String]? = nil
    /// Terms she knows: sets, reps, rest, progressive overload. Optional so older answers still load.
    var knownTerms: [String]? = nil
    /// "targeted" (Whole body / Arms, chest & back / Legs & glutes) or "whole" (whole body each day).
    var splitStyle: String? = nil

    // Health (optional)
    var lifeStage: LifeStage = .notApplicable
    var boneHealth = false
    var metabolic: Metabolic = .none
    var pregnantOrPostpartum = false
    var doctorRestrictions = ""

    // Nutrition
    var diet: DietPattern = .omnivore
    var allergies: Set<Allergen> = []
    var avoidFoods = ""
    var mealsPerDay = 3
    var proteinStruggle = false
    var cooking: CookingStyle = .mix
    var budget: Budget = .moderate

    // Result
    var level: ExperienceLevel = .completeBeginner
    var levelOverridden = false
    var completedAt: Date?

    /// Points-based estimate. Recent time away caps the level, since strength fades.
    var suggestedLevel: ExperienceLevel {
        var score = 0
        if followedProgram { score += 2 }
        if usedTrainer { score += 1 }
        if didStrengthTraining { score += 2 }
        score += gymComfort.rawValue
        if knowsBasicExercises { score += 2 }
        if usedEquipment { score += 1 }
        if trackedWorkouts { score += 1 }
        score += consistency.rawValue * 2
        if knowsStartingWeight { score += 1 }
        if knowsSetsReps { score += 2 }
        var level: ExperienceLevel
        switch score {
        case ..<4: level = .completeBeginner
        case 4..<10: level = .novice
        case 10..<17: level = .intermediate
        default: level = .advanced
        }
        if lastActive == .longer || lastActive == .never { level = min(level, .novice) }
        if lastActive == .underTwoYears { level = min(level, .intermediate) }
        if !didStrengthTraining { level = min(level, .novice) }
        return level
    }

    /// Plain-English reasons behind the level, shown on the result screen.
    var levelReasons: [String] {
        var out: [String] = []
        if !didStrengthTraining { out.append("You haven't done much strength training yet") }
        if consistency.rawValue >= Consistency.oneToThree.rawValue { out.append("You've trained consistently for over a year") }
        if lastActive == .longer || lastActive == .never { out.append("It's been a while since you exercised regularly") }
        if knowsSetsReps { out.append("You already know sets, reps and rest") } else { out.append("We'll explain sets, reps and rest as you go") }
        if gymComfort.rawValue <= Comfort.alittle.rawValue { out.append("Gym equipment still feels new, so we'll show you how to use it") }
        return out
    }
}

extension Assessment {
    var places: Set<WorkoutPlace> {
        get {
            if let raw = placesRaw { return Set(raw.compactMap(WorkoutPlace.init)) }
            return place == .both ? [.home, .gym] : [place]
        }
        set {
            let p = newValue.subtracting([.both])
            placesRaw = p.map(\.rawValue).sorted()
            if p.contains(.gym) && (p.contains(.home) || p.contains(.outdoors)) { place = .both }
            else if p.contains(.gym) { place = .gym }
            else if p.contains(.home) { place = .home }
            else if p.contains(.outdoors) { place = .outdoors }
            else { place = .home }
        }
    }
    var usesTargetedSplit: Bool { (splitStyle ?? "targeted") == "targeted" }

    static let terms = ["Sets", "Reps", "Rest between sets", "Progressive overload"]

    var allGoals: [PrimaryGoal] { [goal] + (moreGoals ?? []).filter { $0 != goal } }
    func has(_ g: PrimaryGoal) -> Bool { allGoals.contains(g) }
}

extension UserProfile {
    var assessment: Assessment? {
        get { assessmentData.flatMap { try? JSONDecoder().decode(Assessment.self, from: $0) } }
        set { assessmentData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }

    var age: Int { max(14, Calendar.current.component(.year, from: Date()) - birthYear) }
}
