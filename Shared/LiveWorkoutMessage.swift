import Foundation

/// What the watch and phone send each other during a mirrored workout.
enum LiveWorkoutMessage: Codable {
    /// Watch → phone: latest numbers.
    case metrics(LiveMetrics)
    /// Phone → watch: the workout on the phone was finished or discarded.
    case endRequested
    /// Phone → watch: name of the workout so the watch can show it.
    case title(String)
    /// Phone → watch: the next set to do, e.g. "Goblet squat · Set 2 · 25 lb × 10". Nil when every set is done.
    case nextUp(String?)
    /// Phone → watch: a countdown is running (rest, warm-up or cool-down step). Nil `until` clears it.
    case countdown(label: String, until: Date?)
    /// Watch → phone: she tapped "Done set" on the watch.
    case completeSet
    /// Watch → phone: skip the rest timer.
    case skipRest

    func encoded() -> Data? { try? JSONEncoder().encode(self) }
    static func decode(_ data: Data) -> LiveWorkoutMessage? { try? JSONDecoder().decode(LiveWorkoutMessage.self, from: data) }
}

struct LiveMetrics: Codable, Equatable {
    var heartRate: Double = 0
    var averageHeartRate: Double = 0
    var activeCalories: Double = 0
    var elapsed: TimeInterval = 0
}
