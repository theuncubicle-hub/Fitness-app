import Foundation

/// What the watch and phone send each other during a mirrored workout.
enum LiveWorkoutMessage: Codable {
    /// Watch → phone: latest numbers.
    case metrics(LiveMetrics)
    /// Phone → watch: the workout on the phone was finished or discarded.
    case endRequested
    /// Phone → watch: name of the workout so the watch can show it.
    case title(String)

    func encoded() -> Data? { try? JSONEncoder().encode(self) }
    static func decode(_ data: Data) -> LiveWorkoutMessage? { try? JSONDecoder().decode(LiveWorkoutMessage.self, from: data) }
}

struct LiveMetrics: Codable, Equatable {
    var heartRate: Double = 0
    var averageHeartRate: Double = 0
    var activeCalories: Double = 0
    var elapsed: TimeInterval = 0
}
