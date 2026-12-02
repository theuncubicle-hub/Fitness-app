import Foundation

enum Pattern: String, Codable, CaseIterable {
    case squat, hinge, lunge, hPush, hPull, vPush, vPull, kneeCurl, kneeExt, glute, core, calves, biceps, triceps,
         lateralDelt, rearDelt, conditioning

    var label: String {
        switch self {
        case .squat: return "Squat"
        case .hinge: return "Hip hinge"
        case .lunge: return "Single leg"
        case .hPush: return "Chest press"
        case .hPull: return "Row"
        case .vPush: return "Overhead press"
        case .vPull: return "Pulldown"
        case .kneeCurl: return "Hamstrings"
        case .kneeExt: return "Quads"
        case .glute: return "Glutes"
        case .core: return "Core"
        case .calves: return "Calves"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .lateralDelt: return "Side shoulders"
        case .rearDelt: return "Rear shoulders"
        case .conditioning: return "Cardio"
        }
    }

    /// Why this kind of movement is in her plan, in everyday terms.
    var purpose: String {
        switch self {
        case .squat: return "Squats build your thighs and glutes, the muscles you use to stand up, climb stairs and carry things."
        case .hinge: return "Hip hinges strengthen the back of your body (glutes and hamstrings) and teach you to lift with your hips, which protects your lower back."
        case .lunge: return "Single-leg work fixes side-to-side imbalances and improves balance."
        case .hPush: return "Pressing builds your chest, shoulders and the backs of your arms for pushing things away from you."
        case .hPull: return "Rows strengthen your upper back for better posture and balance out all the pushing and sitting we do."
        case .vPush: return "Overhead pressing builds shoulder strength for reaching and lifting things up high."
        case .vPull: return "Pulldowns build the wide muscles of your back and help your posture."
        case .kneeCurl: return "Hamstring work balances your thigh muscles and supports your knees."
        case .kneeExt: return "Quad work strengthens the muscles that support your knees."
        case .glute: return "Glute work supports your hips and lower back."
        case .core: return "Core work helps you stay stable and protects your back during every other exercise."
        case .calves: return "Calf work supports your ankles, walking and balance."
        case .biceps: return "Biceps help with carrying and lifting."
        case .triceps: return "Triceps help every pushing movement."
        case .lateralDelt: return "Side-shoulder work rounds out your shoulders."
        case .rearDelt: return "Rear-shoulder work keeps your shoulders healthy and improves posture."
        case .conditioning: return "Cardio strengthens your heart and burns extra calories."
        }
    }

    var isLower: Bool { [.squat, .hinge, .lunge, .kneeCurl, .kneeExt, .glute, .calves].contains(self) }
    var isUpper: Bool { [.hPush, .hPull, .vPush, .vPull, .biceps, .triceps, .lateralDelt, .rearDelt].contains(self) }
}

enum LoadType: String, Codable {
    case machine, dumbbell, single, barbell, cable, band, bodyweight, timed, cardio

    var usesWeight: Bool { [.machine, .dumbbell, .single, .barbell, .cable].contains(self) }
    var perHand: Bool { self == .dumbbell }
}

struct CoachExercise: Codable, Identifiable, Hashable {
    let id: String
    let pattern: Pattern
    let equip: [[String]]
    let level: Int
    let load: LoadType
    let start: [Double]?
    let tags: [String]
    let stab: Int
    let role: String
    let next: String?
    let why: String
    let setup: String
    let adjust: String
    let position: String
    let breathing: String
    let mistakes: [String]
    let safety: String
    let easier: String
    let progress: String

    var isCompound: Bool { role == "compound" }
    var isTimed: Bool { load == .timed }

    func isAvailable(with equipment: Set<String>) -> Bool {
        equip.contains { group in group.allSatisfy { equipment.contains($0) } }
    }

    /// Equipment needed, for display ("Dumbbells or Kettlebells").
    var equipmentText: String {
        let groups = equip.map { group in group.compactMap { EquipmentKind(rawValue: $0)?.label }.joined(separator: " + ") }
            .filter { !$0.isEmpty }
        return groups.isEmpty ? "No equipment" : groups.joined(separator: " or ")
    }
}

struct FlexMove: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let kind: String
    let focus: [String]
    let seconds: Int
    let steps: [String]
    let image: String?
    let symbol: String
    let sides: Bool
    let level: Int
    let avoid: [String]
    let easier: String
    let breath: String
    let sanskrit: String

    var isYoga: Bool { kind == "yoga" }
    var isDynamic: Bool { kind == "dynamic" }
    var isStatic: Bool { kind == "static" }
    var exercise: ExerciseInfo? { image.flatMap { ExerciseLibrary.shared.exercise($0) } }
}

struct FlexRoutine: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let minutes: Int
    let style: String
    let detail: String
    let moves: [String]
}

struct MealIngredient: Codable, Hashable {
    let n: String
    let q: Double
    let u: String
    let a: String
}

struct MealIdea: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let types: [String]
    let diet: String
    let contains: [String]
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let fiber: Double
    let minutes: Int
    let budget: Bool
    let ing: [MealIngredient]
    let steps: [String]
    /// Hands-on minutes and hands-off cooking minutes.
    var prep: Int?
    var cook: Int?
    /// What it cooks in: oven, stove, slow, fridge or none.
    var heat: String?
    var makeAhead: Bool?
    var freezes: Bool?

    var handsOn: Int { prep ?? minutes }
    var cooking: Int { cook ?? 0 }

    func fits(_ a: Assessment?) -> Bool {
        guard let a else { return true }
        if !a.diet.allows(diet) { return false }
        if contains.contains(where: { a.allergies.map(\.rawValue).contains($0) }) { return false }
        let avoid = a.avoidFoods.lowercased().split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.count > 2 }
        let text = (name + " " + ing.map(\.n).joined(separator: " ")).lowercased()
        if avoid.contains(where: { text.contains($0) }) { return false }
        return true
    }
}

/// Loads the bundled coaching content once.
final class CoachLibrary {
    static let shared = CoachLibrary()

    let exercises: [CoachExercise]
    let moves: [FlexMove]
    let routines: [FlexRoutine]
    let meals: [MealIdea]
    private let byID: [String: CoachExercise]
    private let movesByID: [String: FlexMove]

    private init() {
        func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
            guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(T.self, from: data)
        }
        struct FlexFile: Decodable { let moves: [FlexMove]; let routines: [FlexRoutine] }
        exercises = load("coach_exercises", as: [CoachExercise].self) ?? []
        let flex = load("flexibility", as: FlexFile.self)
        moves = flex?.moves ?? []
        routines = flex?.routines ?? []
        meals = load("meals", as: [MealIdea].self) ?? []
        byID = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        movesByID = Dictionary(moves.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func exercise(_ id: String) -> CoachExercise? { byID[id] }
    func move(_ id: String) -> FlexMove? { movesByID[id] }
}
