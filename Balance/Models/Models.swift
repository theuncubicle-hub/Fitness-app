import Foundation
import SwiftData

// Everything here is stored only on this iPhone (SwiftData, no cloud sync).

// MARK: - Profile & goals

enum Sex: String, CaseIterable, Identifiable {
    case female, male
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum ActivityLevel: String, CaseIterable, Identifiable {
    case sedentary, light, moderate, active, veryActive
    var id: String { rawValue }
    var label: String {
        switch self {
        case .sedentary: return "Mostly sitting"
        case .light: return "Lightly active"
        case .moderate: return "Moderately active"
        case .active: return "Very active"
        case .veryActive: return "Extremely active"
        }
    }
    var detail: String {
        switch self {
        case .sedentary: return "Desk job, little walking"
        case .light: return "On your feet some of the day"
        case .moderate: return "On your feet most of the day"
        case .active: return "Physical job or daily training"
        case .veryActive: return "Hard training twice a day"
        }
    }
    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .active: return 1.725
        case .veryActive: return 1.9
        }
    }
}

@Model
final class UserProfile {
    var createdAt: Date = Date()
    var name: String = ""
    var sexRaw: String = Sex.female.rawValue
    var birthYear: Int = 1990
    var heightCm: Double = 165
    var startWeightKg: Double = 70
    var goalWeightKg: Double = 65
    var activityRaw: String = ActivityLevel.light.rawValue
    /// Planned change per week in kg. Negative = lose, positive = gain.
    var weeklyChangeKg: Double = -0.45
    /// When set, replaces the calculated daily calorie budget.
    var calorieOverride: Int?
    var proteinPct: Double = 0.30
    var carbsPct: Double = 0.40
    var fatPct: Double = 0.30
    var usesMetric: Bool = false
    var addExerciseCalories: Bool = true
    var healthEnabled: Bool = false
    var onboarded: Bool = false
    /// Fitness assessment answers (JSON of `Assessment`), nil until she takes it.
    var assessmentData: Data?
    /// Macro targets from the coach (protein by body weight) instead of fixed percentages.
    var useCoachMacros: Bool = true

    init() {}

    var sex: Sex {
        get { Sex(rawValue: sexRaw) ?? .female }
        set { sexRaw = newValue.rawValue }
    }
    var activity: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .light }
        set { activityRaw = newValue.rawValue }
    }
}

// MARK: - Food

enum Meal: String, CaseIterable, Identifiable, Codable {
    case breakfast, lunch, dinner, snacks
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .breakfast: return "sunrise"
        case .lunch: return "sun.max"
        case .dinner: return "moon.stars"
        case .snacks: return "carrot"
        }
    }
    /// Best guess for which meal she's logging, based on the time of day.
    static var now: Meal {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 4..<11: return .breakfast
        case 11..<15: return .lunch
        case 15..<17: return .snacks
        case 17..<22: return .dinner
        default: return .snacks
        }
    }
}

enum FoodSource: String {
    case usda, barcode, custom, quick
}

/// A food she has used or created. Holds nutrition for one "base serving".
@Model
final class FoodItem {
    @Attribute(.unique) var key: String = UUID().uuidString
    var name: String = ""
    var brand: String = ""
    var sourceRaw: String = FoodSource.custom.rawValue
    var barcode: String?
    var baseLabel: String = "1 serving"
    /// Grams in the base serving, when known. Enables gram and portion choices.
    var baseGrams: Double?
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var portionsData: Data?
    var unknownRaw: String = ""
    var lastUsed: Date = Date.distantPast
    var useCount: Int = 0
    var isFavorite: Bool = false

    init(key: String, name: String, brand: String = "", source: FoodSource) {
        self.key = key
        self.name = name
        self.brand = brand
        self.sourceRaw = source.rawValue
    }

    var source: FoodSource { FoodSource(rawValue: sourceRaw) ?? .custom }

    var portions: [Portion] {
        get {
            guard let portionsData, let list = try? JSONDecoder().decode([Portion].self, from: portionsData) else { return [] }
            return list
        }
        set { portionsData = try? JSONEncoder().encode(newValue) }
    }
}

struct Portion: Codable, Hashable {
    var label: String
    var grams: Double
}

/// One thing she ate. Totals are stored so later edits to a food don't rewrite history.
@Model
final class FoodEntry {
    var id: UUID = UUID()
    var day: Date = Date()
    var mealRaw: String = Meal.snacks.rawValue
    var loggedAt: Date = Date()
    var foodKey: String = ""
    var name: String = ""
    var brand: String = ""
    var amountLabel: String = ""
    /// How many base servings (or grams ÷ base grams) were eaten. Used to re-open and edit.
    var multiplier: Double = 1
    var kcal: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var unknownRaw: String = ""
    /// Set for drinks: coffee, soda, energy, alcohol, tea, juice, milk. Empty for food.
    var drinkKind: String = ""
    var caffeineMg: Double = 0
    /// US standard drinks (14 g of alcohol each).
    var standardDrinks: Double = 0

    init(day: Date, meal: Meal) {
        self.day = Calendar.current.startOfDay(for: day)
        self.mealRaw = meal.rawValue
    }

    var meal: Meal {
        get { Meal(rawValue: mealRaw) ?? .snacks }
        set { mealRaw = newValue.rawValue }
    }
}

@Model
final class WeightEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var kg: Double = 0
    var fromHealth: Bool = false

    init(date: Date, kg: Double, fromHealth: Bool = false) {
        self.date = date
        self.kg = kg
        self.fromHealth = fromHealth
    }
}

// MARK: - Training

@Model
final class Routine {
    var id: UUID = UUID()
    var name: String = ""
    var createdAt: Date = Date()
    var lastPerformed: Date?
    var notes: String = ""
    @Relationship(deleteRule: .cascade, inverse: \RoutineExercise.routine)
    var items: [RoutineExercise] = []

    init(name: String) { self.name = name }

    var orderedItems: [RoutineExercise] { items.sorted { $0.order < $1.order } }
}

@Model
final class RoutineExercise {
    var exerciseID: String = ""
    var order: Int = 0
    var setCount: Int = 3
    var targetReps: Int = 10
    var restSeconds: Int = 90
    var routine: Routine?

    init(exerciseID: String, order: Int, setCount: Int = 3, targetReps: Int = 10, restSeconds: Int = 90) {
        self.exerciseID = exerciseID
        self.order = order
        self.setCount = setCount
        self.targetReps = targetReps
        self.restSeconds = restSeconds
    }
}

@Model
final class Workout {
    var id: UUID = UUID()
    var name: String = "Workout"
    var startedAt: Date = Date()
    var endedAt: Date?
    var routineID: UUID?
    var notes: String = ""
    var activeCalories: Double = 0
    var averageHeartRate: Double = 0
    var recordedByWatch: Bool = false
    /// Set when the workout came from her plan.
    var planDayID: String = ""
    /// False while the workout sits on its Ready screen; the clock starts when she taps Start.
    var clockStarted: Bool = true
    var pausedAt: Date?
    var pausedSeconds: Double = 0
    /// Checked off in the workout (or done automatically when the guided session finishes).
    var warmupDone: Bool = false
    var cooldownDone: Bool = false
    @Relationship(deleteRule: .cascade, inverse: \WorkoutExercise.workout)
    var exercises: [WorkoutExercise] = []

    init(name: String) { self.name = name }

    var orderedExercises: [WorkoutExercise] { exercises.sorted { $0.order < $1.order } }
    var isActive: Bool { endedAt == nil }
    var isPaused: Bool { pausedAt != nil }
    var duration: TimeInterval {
        guard clockStarted else { return 0 }
        let end = endedAt ?? pausedAt ?? Date()
        return max(0, end.timeIntervalSince(startedAt) - pausedSeconds)
    }
    var completedSets: [WorkoutSet] { exercises.flatMap { $0.sets.filter(\.isDone) } }
    var volumeKg: Double { completedSets.reduce(0) { $0 + $1.weightKg * Double($1.reps) } }
}

@Model
final class WorkoutExercise {
    var exerciseID: String = ""
    var name: String = ""
    var order: Int = 0
    var restSeconds: Int = 90
    var notes: String = ""
    /// Links back to the plan item so progress can update the plan.
    var planItemID: String = ""
    var repLow: Int = 0
    var repHigh: Int = 0
    /// Exercises sharing a letter are a superset: do one set of each, then rest.
    var supersetGroup: String = ""
    @Relationship(deleteRule: .cascade, inverse: \WorkoutSet.exercise)
    var sets: [WorkoutSet] = []
    var workout: Workout?

    init(exerciseID: String, name: String, order: Int, restSeconds: Int) {
        self.exerciseID = exerciseID
        self.name = name
        self.order = order
        self.restSeconds = restSeconds
    }

    var orderedSets: [WorkoutSet] { sets.sorted { $0.order < $1.order } }
}

enum SetKind: String, CaseIterable {
    case normal, warmup, drop, failure
    var short: String {
        switch self {
        case .normal: return ""
        case .warmup: return "W"
        case .drop: return "D"
        case .failure: return "F"
        }
    }
    var label: String {
        switch self {
        case .normal: return "Normal set"
        case .warmup: return "Warm-up"
        case .drop: return "Drop set"
        case .failure: return "To failure"
        }
    }
}

@Model
final class WorkoutSet {
    var order: Int = 0
    var weightKg: Double = 0
    var reps: Int = 0
    var isDone: Bool = false
    var kindRaw: String = SetKind.normal.rawValue
    var completedAt: Date?
    /// For cardio and sports: how long and how far.
    var durationSeconds: Double = 0
    var distanceMeters: Double = 0
    /// How hard the set felt, 1–10 (0 = not rated). 8 means about 2 reps left.
    var rpe: Int = 0
    var exercise: WorkoutExercise?

    init(order: Int, weightKg: Double = 0, reps: Int = 0) {
        self.order = order
        self.weightKg = weightKg
        self.reps = reps
    }

    var kind: SetKind {
        get { SetKind(rawValue: kindRaw) ?? .normal }
        set { kindRaw = newValue.rawValue }
    }
}

/// Exercises she adds herself (the library covers the rest).
@Model
final class CustomExercise {
    var id: String = "custom-" + UUID().uuidString
    var name: String = ""
    var muscle: String = ""
    var equipment: String = ""
    /// Her own how-to notes, shown on the exercise.
    var notes: String = ""

    init(name: String, muscle: String, equipment: String) {
        self.name = name
        self.muscle = muscle
        self.equipment = equipment
    }
}

/// A workout location and the equipment there (e.g. Home, Gym).
@Model
final class EquipmentProfile {
    var id: UUID = UUID()
    var name: String = "Home"
    var placeRaw: String = "home"
    var equipment: [String] = []
    var dumbbellMinKg: Double = 0
    var dumbbellMaxKg: Double = 0
    /// The exact weights she owns here (JSON of `OwnedWeights`). Nil until she's set them.
    var weightsData: Data?
    var isActive: Bool = false
    var createdAt: Date = Date()

    init(name: String, place: String, equipment: [String], isActive: Bool) {
        self.name = name
        self.placeRaw = place
        self.equipment = equipment
        self.isActive = isActive
    }
}

/// Small JSON documents (training plan, meal plan, coach notes).
@Model
final class StoredDoc {
    @Attribute(.unique) var key: String = ""
    var data: Data = Data()
    var updatedAt: Date = Date()

    init(key: String, data: Data) {
        self.key = key
        self.data = data
    }
}

enum AppSchema {
    static let models: [any PersistentModel.Type] = [
        UserProfile.self, FoodItem.self, FoodEntry.self, WeightEntry.self,
        Routine.self, RoutineExercise.self, Workout.self, WorkoutExercise.self, WorkoutSet.self,
        CustomExercise.self, EquipmentProfile.self, StoredDoc.self,
        CoachMemory.self, BodyMeasurement.self, ChatEntry.self, WaterEntry.self,
    ]
}

/// A fact the coach remembers, saved only after she approves it.
@Model
final class CoachMemory {
    var id: UUID = UUID()
    var text: String = ""
    var createdAt: Date = Date()

    init(text: String) { self.text = text }
}

/// Water she drank. Stored in fluid ounces.
@Model
final class WaterEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var oz: Double = 0

    init(oz: Double, date: Date = Date()) {
        self.oz = oz
        self.date = date
    }
}

/// One saved message in the coach conversation, kept on this iPhone until she clears it.
@Model
final class ChatEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var fromUser: Bool = false
    var text: String = ""
    var question: String = ""
    var fromRules: Bool = false
    var offersSave: Bool = false

    init(_ m: ChatMessage) {
        date = m.date
        fromUser = m.fromUser
        text = m.text
        question = m.question
        fromRules = m.fromRules
        offersSave = m.offersSave
    }

    var message: ChatMessage {
        ChatMessage(fromUser: fromUser, text: text, question: question, offersSave: offersSave, fromRules: fromRules, date: date)
    }
}

/// Body measurements, stored in centimeters. Empty spots stay nil (unknown, not zero).
@Model
final class BodyMeasurement {
    var id: UUID = UUID()
    var date: Date = Date()
    var neckCm: Double?
    var chestCm: Double?
    var waistCm: Double?
    var hipsCm: Double?
    var leftArmCm: Double?
    var rightArmCm: Double?
    var leftThighCm: Double?
    var rightThighCm: Double?

    init(date: Date = Date()) { self.date = date }
}


extension FoodItem {
    var unknownNutrients: Set<String> {
        get { Set(unknownRaw.split(separator: ",").map(String.init)) }
        set { unknownRaw = newValue.sorted().joined(separator: ",") }
    }
}

extension FoodEntry {
    var unknownNutrients: Set<String> {
        get { Set(unknownRaw.split(separator: ",").map(String.init)) }
        set { unknownRaw = newValue.sorted().joined(separator: ",") }
    }
}
