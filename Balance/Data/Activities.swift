import Foundation
import HealthKit

/// Apple Watch–style activities (cardio, mind and body, sports) added to the exercise library.
/// Activities the library already had (treadmill running, rowing, etc.) aren't repeated; they're mapped instead.
enum ActivityCatalog {
    struct Activity {
        let id: String
        let name: String
        let kind: String          // "cardio" or "sports"
        let type: HKWorkoutActivityType
        let indoor: Bool
        let tracksDistance: Bool
        var equipment: String = "body only"
    }

    static let added: [Activity] = [
        // Cardio
        .init(id: "act-outdoor-walk", name: "Outdoor Walk", kind: "cardio", type: .walking, indoor: false, tracksDistance: true),
        .init(id: "act-outdoor-run", name: "Outdoor Run", kind: "cardio", type: .running, indoor: false, tracksDistance: true),
        .init(id: "act-hiking", name: "Hiking", kind: "cardio", type: .hiking, indoor: false, tracksDistance: true),
        .init(id: "act-pool-swim", name: "Pool Swim", kind: "cardio", type: .swimming, indoor: true, tracksDistance: true),
        .init(id: "act-open-water-swim", name: "Open Water Swim", kind: "cardio", type: .swimming, indoor: false, tracksDistance: true),
        .init(id: "act-hiit", name: "HIIT", kind: "cardio", type: .highIntensityIntervalTraining, indoor: true, tracksDistance: false),
        .init(id: "act-mixed-cardio", name: "Mixed Cardio", kind: "cardio", type: .mixedCardio, indoor: true, tracksDistance: false),
        .init(id: "act-cardio-dance", name: "Cardio Dance", kind: "cardio", type: .cardioDance, indoor: true, tracksDistance: false),
        .init(id: "act-social-dance", name: "Social Dance", kind: "cardio", type: .socialDance, indoor: true, tracksDistance: false),
        .init(id: "act-kickboxing", name: "Kickboxing", kind: "cardio", type: .kickboxing, indoor: true, tracksDistance: false),
        .init(id: "act-boxing", name: "Boxing", kind: "cardio", type: .boxing, indoor: true, tracksDistance: false),
        .init(id: "act-cross-training", name: "Cross Training", kind: "cardio", type: .crossTraining, indoor: true, tracksDistance: false),
        .init(id: "act-stairs", name: "Stairs", kind: "cardio", type: .stairs, indoor: true, tracksDistance: false),
        .init(id: "act-water-fitness", name: "Water Fitness", kind: "cardio", type: .waterFitness, indoor: true, tracksDistance: false),
        .init(id: "act-pilates", name: "Pilates", kind: "cardio", type: .pilates, indoor: true, tracksDistance: false),
        .init(id: "act-barre", name: "Barre", kind: "cardio", type: .barre, indoor: true, tracksDistance: false),
        .init(id: "act-yoga", name: "Yoga", kind: "stretching", type: .yoga, indoor: true, tracksDistance: false),
        .init(id: "act-tai-chi", name: "Tai Chi", kind: "stretching", type: .taiChi, indoor: true, tracksDistance: false),
        .init(id: "act-mind-body", name: "Mind and Body", kind: "stretching", type: .mindAndBody, indoor: true, tracksDistance: false),
        .init(id: "act-cooldown", name: "Cooldown", kind: "stretching", type: .cooldown, indoor: true, tracksDistance: false),
        // Sports
        .init(id: "act-pickleball", name: "Pickleball", kind: "sports", type: .pickleball, indoor: false, tracksDistance: false),
        .init(id: "act-tennis", name: "Tennis", kind: "sports", type: .tennis, indoor: false, tracksDistance: false),
        .init(id: "act-basketball", name: "Basketball", kind: "sports", type: .basketball, indoor: true, tracksDistance: false),
        .init(id: "act-soccer", name: "Soccer", kind: "sports", type: .soccer, indoor: false, tracksDistance: false),
        .init(id: "act-volleyball", name: "Volleyball", kind: "sports", type: .volleyball, indoor: true, tracksDistance: false),
        .init(id: "act-softball", name: "Softball", kind: "sports", type: .softball, indoor: false, tracksDistance: false),
        .init(id: "act-golf", name: "Golf", kind: "sports", type: .golf, indoor: false, tracksDistance: true),
        .init(id: "act-bowling", name: "Bowling", kind: "sports", type: .bowling, indoor: true, tracksDistance: false),
        .init(id: "act-climbing", name: "Climbing", kind: "sports", type: .climbing, indoor: true, tracksDistance: false),
        .init(id: "act-badminton", name: "Badminton", kind: "sports", type: .badminton, indoor: true, tracksDistance: false),
        .init(id: "act-table-tennis", name: "Table Tennis", kind: "sports", type: .tableTennis, indoor: true, tracksDistance: false),
        .init(id: "act-racquetball", name: "Racquetball", kind: "sports", type: .racquetball, indoor: true, tracksDistance: false),
        .init(id: "act-martial-arts", name: "Martial Arts", kind: "sports", type: .martialArts, indoor: true, tracksDistance: false),
        .init(id: "act-hockey", name: "Hockey", kind: "sports", type: .hockey, indoor: true, tracksDistance: false),
        .init(id: "act-skiing", name: "Downhill Skiing", kind: "sports", type: .downhillSkiing, indoor: false, tracksDistance: true),
        .init(id: "act-snowboarding", name: "Snowboarding", kind: "sports", type: .snowboarding, indoor: false, tracksDistance: true),
        .init(id: "act-paddling", name: "Paddling", kind: "sports", type: .paddleSports, indoor: false, tracksDistance: true),
        .init(id: "act-outdoor-rowing", name: "Outdoor Rowing", kind: "sports", type: .rowing, indoor: false, tracksDistance: true),
        .init(id: "act-surfing", name: "Surfing", kind: "sports", type: .surfingSports, indoor: false, tracksDistance: false),
    ]

    /// Library cardio entries that already cover an Apple Watch activity.
    static let mapped: [String: (HKWorkoutActivityType, Bool)] = [
        "bicycling": (.cycling, false),
        "bicycling-stationary": (.cycling, true),
        "recumbent-bike": (.cycling, true),
        "elliptical-trainer": (.elliptical, true),
        "jogging-treadmill": (.running, true),
        "running-treadmill": (.running, true),
        "walking-treadmill": (.walking, true),
        "rowing-stationary": (.rowing, true),
        "stairmaster": (.stairClimbing, true),
        "step-mill": (.stairClimbing, true),
        "rope-jumping": (.jumpRope, true),
        "skating": (.skatingSports, false),
        "trail-running-walking": (.hiking, false),
        "prowler-sprint": (.running, false),
    ]

    /// Distance makes sense for these library entries too.
    static let mappedDistance: Set<String> = ["bicycling", "bicycling-stationary", "recumbent-bike", "elliptical-trainer",
                                               "jogging-treadmill", "running-treadmill", "walking-treadmill", "rowing-stationary",
                                               "trail-running-walking", "skating"]

    static var infos: [ExerciseInfo] {
        added.map { a in
            ExerciseInfo(id: a.id, name: a.name, category: a.kind, equipment: a.equipment, level: "beginner",
                         primary: [a.kind == "sports" ? "sports" : a.kind == "stretching" ? "mobility" : "cardio"],
                         secondary: [], steps: [], frames: 0)
        }
    }

    /// The Apple Watch workout type for an exercise, if it's an activity.
    static func watchType(for id: String) -> (type: HKWorkoutActivityType, indoor: Bool)? {
        if let a = added.first(where: { $0.id == id }) { return (a.type, a.indoor) }
        if let m = mapped[id] { return (m.0, m.1) }
        return nil
    }

    static func symbol(for info: ExerciseInfo) -> String? {
        let n = info.name.lowercased()
        let table: [(String, String)] = [("walk", "figure.walk"), ("run", "figure.run"), ("hik", "figure.hiking"),
            ("swim", "figure.pool.swim"), ("dance", "figure.dance"), ("pickleball", "figure.pickleball"),
            ("tennis", "figure.tennis"), ("basketball", "figure.basketball"), ("soccer", "figure.soccer"),
            ("golf", "figure.golf"), ("yoga", "figure.yoga"), ("pilates", "figure.pilates"), ("boxing", "figure.boxing"),
            ("kickboxing", "figure.kickboxing"), ("climb", "figure.climbing"), ("ski", "figure.skiing.downhill"),
            ("snowboard", "figure.snowboarding"), ("bowling", "figure.bowling"), ("volleyball", "figure.volleyball"),
            ("hiit", "figure.highintensity.intervaltraining"), ("barre", "figure.barre"), ("tai chi", "figure.taichi"),
            ("cooldown", "figure.cooldown"), ("stairs", "figure.stairs"), ("cycl", "figure.outdoor.cycle"),
            ("bike", "figure.indoor.cycle"), ("elliptical", "figure.elliptical"), ("row", "figure.rower"),
            ("stair", "figure.stair.stepper"), ("rope", "figure.jumprope"), ("surf", "figure.surfing")]
        guard isTimeBased(info) else { return nil }
        return table.first(where: { n.contains($0.0) })?.1 ?? (info.category == "sports" ? "sportscourt" : "figure.mixed.cardio")
    }

    static func tracksDistance(_ id: String) -> Bool {
        added.first(where: { $0.id == id })?.tracksDistance ?? mappedDistance.contains(id)
    }

    /// Logged by time (and distance) instead of weight × reps.
    static func isTimeBased(_ info: ExerciseInfo?) -> Bool {
        guard let info else { return false }
        return info.id.hasPrefix("act-") || mapped[info.id] != nil
    }
}
