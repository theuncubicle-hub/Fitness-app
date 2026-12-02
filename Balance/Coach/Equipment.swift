import Foundation
import SwiftData

enum EquipmentKind: String, CaseIterable, Identifiable, Codable {
    // Free weights and home
    case dumbbells, adjustableDumbbells, barbell, plates, kettlebells, bands, bench, rack, pullUpBar, mat, stabilityBall, vibrationPlate, bicycle
    // Machines
    case homeGym, cableMachine, latPulldown, smithMachine, legPress, chestPressMachine, shoulderPressMachine, legCurl, legExtension
    // Cardio
    case treadmill, walkingPad, exerciseBike, rower, elliptical, stairClimber, cardio

    var id: String { rawValue }

    var label: String {
        switch self {
        case .dumbbells: return "Dumbbells"
        case .adjustableDumbbells: return "Adjustable dumbbells"
        case .barbell: return "Barbell"
        case .plates: return "Weight plates"
        case .kettlebells: return "Kettlebells"
        case .bands: return "Resistance bands"
        case .bench: return "Bench"
        case .rack: return "Squat rack"
        case .pullUpBar: return "Pull-up bar"
        case .mat: return "Exercise mat"
        case .stabilityBall: return "Exercise ball"
        case .vibrationPlate: return "Vibration plate"
        case .bicycle: return "Bike (outdoor)"
        case .homeGym: return "Home gym station"
        case .cableMachine: return "Cable machine"
        case .latPulldown: return "Lat pulldown"
        case .smithMachine: return "Smith machine"
        case .legPress: return "Leg press"
        case .chestPressMachine: return "Chest press machine"
        case .shoulderPressMachine: return "Shoulder press machine"
        case .legCurl: return "Leg curl machine"
        case .legExtension: return "Leg extension machine"
        case .treadmill: return "Treadmill"
        case .walkingPad: return "Walking pad"
        case .exerciseBike: return "Exercise bike"
        case .rower: return "Rowing machine"
        case .elliptical: return "Elliptical"
        case .stairClimber: return "Stair climber"
        case .cardio: return "Other cardio machine"
        }
    }

    var symbol: String {
        switch self {
        case .dumbbells, .adjustableDumbbells: return "dumbbell"
        case .barbell, .plates, .rack: return "figure.strengthtraining.traditional"
        case .kettlebells: return "scalemass"
        case .bands: return "point.topleft.down.to.point.bottomright.curvepath"
        case .bench: return "rectangle.portrait"
        case .pullUpBar: return "figure.play"
        case .mat: return "rectangle"
        case .stabilityBall: return "circle"
        case .vibrationPlate: return "waveform.path"
        case .bicycle: return "bicycle"
        case .treadmill, .walkingPad: return "figure.walk.treadmill"
        case .exerciseBike, .cardio: return "figure.indoor.cycle"
        case .rower: return "figure.indoor.rower"
        case .elliptical: return "figure.elliptical"
        case .stairClimber: return "figure.stair.stepper"
        default: return "gearshape.2"
        }
    }

    enum Group: String, CaseIterable { case free = "Free weights and accessories", machines = "Machines", cardio = "Cardio" }

    var group: Group {
        switch self {
        case .homeGym, .cableMachine, .latPulldown, .smithMachine, .legPress, .chestPressMachine, .shoulderPressMachine, .legCurl, .legExtension:
            return .machines
        case .treadmill, .walkingPad, .exerciseBike, .rower, .elliptical, .stairClimber, .cardio: return .cardio
        default: return .free
        }
    }

    /// Everything a commercial gym usually has.
    static let fullGym: [EquipmentKind] = [.dumbbells, .barbell, .plates, .kettlebells, .bench, .rack, .pullUpBar, .mat,
                                           .cableMachine, .latPulldown, .smithMachine, .legPress, .chestPressMachine,
                                           .shoulderPressMachine, .legCurl, .legExtension, .cardio, .bands, .stabilityBall,
                                           .treadmill, .exerciseBike, .rower, .elliptical, .stairClimber]

    /// Cardio machines someone might have at home.
    static let homeCardio: [EquipmentKind] = [.walkingPad, .treadmill, .exerciseBike, .rower, .elliptical, .stairClimber]
}

extension Set where Element == String {
    /// Adds what combined equipment implies (a home gym station has a cable and a lat pulldown, etc.).
    var expandedEquipment: Set<String> {
        var out = self
        if contains(EquipmentKind.adjustableDumbbells.rawValue) { out.insert(EquipmentKind.dumbbells.rawValue) }
        if contains(EquipmentKind.homeGym.rawValue) {
            out.formUnion([EquipmentKind.cableMachine, .latPulldown, .legExtension, .legCurl].map(\.rawValue))
        }
        if contains(EquipmentKind.cableMachine.rawValue) { out.insert(EquipmentKind.latPulldown.rawValue) }
        // Any specific cardio machine counts for the coach's cardio finishers.
        if !out.isDisjoint(with: EquipmentKind.homeCardio.map(\.rawValue)) { out.insert(EquipmentKind.cardio.rawValue) }
        return out
    }
}

/// The specific weights she owns at a place, so workouts only suggest weights she can actually pick up.
struct OwnedWeights: Codable, Equatable {
    var kettlebellsKg: [Double] = []
    /// True if she has two of each kettlebell (for double-kettlebell moves).
    var kettlebellPairs = false
    /// Fixed dumbbells she owns. Empty means "use the lightest–heaviest range" instead.
    var dumbbellsKg: [Double] = []
    var barbellKg: Double = 0
    /// Plate sizes she has (pairs assumed).
    var platesKg: [Double] = []
    var bands: [String] = []

    static let bandLevels = ["Extra light", "Light", "Medium", "Heavy", "Extra heavy"]

    /// Common sizes to tap, in her units, converted to kg.
    static func kettlebellChoices(metric: Bool) -> [Double] {
        metric ? [4, 6, 8, 10, 12, 14, 16, 18, 20, 24, 28, 32] : [5, 8, 10, 15, 18, 20, 25, 26, 30, 35, 40, 45, 50, 53, 60, 70].map { $0 / Units.lbPerKg }
    }
    static func dumbbellChoices(metric: Bool) -> [Double] {
        metric ? [1, 2, 3, 4, 5, 6, 7.5, 8, 10, 12.5, 15, 17.5, 20, 22.5, 25] : [2, 3, 5, 8, 10, 12, 15, 20, 25, 30, 35, 40, 45, 50].map { $0 / Units.lbPerKg }
    }
    static func plateChoices(metric: Bool) -> [Double] {
        metric ? [1.25, 2.5, 5, 10, 15, 20, 25] : [2.5, 5, 10, 25, 35, 45].map { $0 / Units.lbPerKg }
    }
    static func barbellChoices(metric: Bool) -> [Double] {
        metric ? [10, 15, 20] : [15, 35, 45].map { $0 / Units.lbPerKg }
    }

    /// Every total she can load on her barbell (bar plus matched plate pairs, up to two of each size per side).
    var barbellLoads: [Double] {
        guard barbellKg > 0 else { return [] }
        var sums: Set<Double> = [0]
        for plate in platesKg {
            var next = sums
            for s in sums { next.insert(s + plate * 2); next.insert(s + plate * 4) }
            sums = next
        }
        return sums.map { ($0 + barbellKg).rounded(toPlaces: 2) }.sorted()
    }

    /// The weights she owns for an exercise, or nil if there's no fixed list to snap to.
    func options(for e: CoachExercise) -> [Double]? {
        let needsKettlebell = e.equip.allSatisfy { $0.contains(EquipmentKind.kettlebells.rawValue) }
        if needsKettlebell { return kettlebellsKg.isEmpty ? nil : kettlebellsKg.sorted() }
        switch e.load {
        case .dumbbell, .single:
            var list = dumbbellsKg
            if e.equip.contains(where: { $0.contains(EquipmentKind.kettlebells.rawValue) }) { list += kettlebellsKg }
            return list.isEmpty ? nil : Array(Set(list)).sorted()
        case .barbell:
            let loads = barbellLoads
            return loads.isEmpty ? nil : loads
        default:
            return nil
        }
    }

    /// The closest owned weight at or below `kg` (or the lightest she has).
    func snapDown(_ kg: Double, for e: CoachExercise) -> Double {
        guard let list = options(for: e), let lightest = list.first else { return kg }
        return list.last(where: { $0 <= kg + 0.05 }) ?? lightest
    }

    /// The next owned weight above `kg`, or `kg` if she has nothing heavier.
    func nextUp(from kg: Double, for e: CoachExercise) -> Double? {
        guard let list = options(for: e) else { return nil }
        return list.first(where: { $0 > kg + 0.05 }) ?? kg
    }
}

extension Double {
    func rounded(toPlaces places: Int) -> Double {
        let f = pow(10, Double(places))
        return (self * f).rounded() / f
    }
}

extension EquipmentProfile {
    var ownedWeights: OwnedWeights {
        get { weightsData.flatMap { try? JSONDecoder().decode(OwnedWeights.self, from: $0) } ?? OwnedWeights() }
        set { weightsData = try? JSONEncoder().encode(newValue) }
    }

    var place: WorkoutPlace { WorkoutPlace(rawValue: placeRaw) ?? .home }
    var available: Set<String> { Set(equipment).expandedEquipment }
    var hasDumbbellRange: Bool { dumbbellMaxKg > 0 }

    static func active(in context: ModelContext) -> EquipmentProfile? {
        let all = (try? context.fetch(FetchDescriptor<EquipmentProfile>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        return all.first(where: \.isActive) ?? all.first
    }

    func activate(in context: ModelContext) {
        let all = (try? context.fetch(FetchDescriptor<EquipmentProfile>())) ?? []
        for p in all { p.isActive = (p.id == id) }
    }
}

// MARK: - Stored JSON documents

enum DocStore {
    static func load<T: Decodable>(_ type: T.Type, key: String, in context: ModelContext) -> T? {
        let k = key
        guard let doc = try? context.fetch(FetchDescriptor<StoredDoc>(predicate: #Predicate { $0.key == k })).first else { return nil }
        return try? JSONDecoder().decode(T.self, from: doc.data)
    }

    static func save<T: Encodable>(_ value: T, key: String, in context: ModelContext) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        let k = key
        if let doc = try? context.fetch(FetchDescriptor<StoredDoc>(predicate: #Predicate { $0.key == k })).first {
            doc.data = data
            doc.updatedAt = Date()
        } else {
            context.insert(StoredDoc(key: key, data: data))
        }
    }

    static func remove(key: String, in context: ModelContext) {
        let k = key
        for doc in (try? context.fetch(FetchDescriptor<StoredDoc>(predicate: #Predicate { $0.key == k }))) ?? [] {
            context.delete(doc)
        }
    }
}

// MARK: - Cardio machines at home

/// Which cardio machines she has at home, and their limits, so guided sessions only ask for settings the machine can do.
struct CardioGear: Codable, Equatable {
    var machines: [String] = []
    var treadmillMaxMph: Double = 10
    var treadmillMaxIncline: Double = 12
    var padMaxMph: Double = 4
    /// False until she's answered the question; older installs keep seeing the treadmill workout.
    var answered = false

    static let key = "cardioGear"

    func has(_ kind: EquipmentKind) -> Bool { machines.contains(kind.rawValue) }

    static func load(_ context: ModelContext) -> CardioGear { DocStore.load(CardioGear.self, key: key, in: context) ?? CardioGear() }

    /// Saves and keeps the home equipment profile's cardio machines in step.
    static func save(_ gear: CardioGear, _ context: ModelContext) {
        DocStore.save(gear, key: key, in: context)
        let profiles = (try? context.fetch(FetchDescriptor<EquipmentProfile>())) ?? []
        let cardioKinds = Set(EquipmentKind.homeCardio.map(\.rawValue))
        for p in profiles where p.place != .gym {
            p.equipment = (Set(p.equipment).subtracting(cardioKinds).union(gear.machines)).sorted()
        }
        try? context.save()
    }
}
