import Foundation

/// The next planned workout, copied to the watch so she can train without her phone.
struct WatchPlanWorkout: Codable, Equatable {
    var dayID: String
    var name: String
    var focus: String
    var metric: Bool
    var exercises: [Exercise]

    struct Exercise: Codable, Equatable, Identifiable {
        var id: String          // plan item id
        var exerciseID: String
        var name: String
        var sets: Int
        var reps: Int
        /// In her units (lb or kg). 0 for bodyweight.
        var weight: Double
        var rest: Int
        var timed: Bool
    }

    var unit: String { metric ? "kg" : "lb" }
}

/// A workout done on the watch alone, sent back to the phone.
struct WatchFinishedWorkout: Codable {
    var dayID: String
    var name: String
    var startedAt: Date
    var endedAt: Date
    var metric: Bool
    var activeCalories: Double
    var averageHeartRate: Double
    var exercises: [Done]

    struct Done: Codable {
        var planItemID: String
        var exerciseID: String
        var name: String
        var rest: Int
        var sets: [SetDone]
    }

    struct SetDone: Codable {
        var weight: Double
        var reps: Int
        var at: Date
    }
}
