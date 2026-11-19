import Foundation
import SwiftData

enum EquipmentKind: String, CaseIterable, Identifiable, Codable {
    // Free weights and home
    case dumbbells, adjustableDumbbells, barbell, plates, kettlebells, bands, bench, rack, pullUpBar, mat, stabilityBall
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

extension EquipmentProfile {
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
