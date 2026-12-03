import Foundation
import Observation
import WatchKit

/// A planned workout done on the watch without the phone: sets, Crown edits, rest buzz, sync back.
@Observable
final class PlanSession {
    static let shared = PlanSession()

    private(set) var plan: WatchPlanWorkout?
    private(set) var exerciseIndex = 0
    private(set) var setIndex = 0
    var weight: Double = 0
    var reps: Int = 0
    private(set) var startedAt: Date?
    @ObservationIgnored private var done: [Int: [WatchFinishedWorkout.SetDone]] = [:]

    var isActive: Bool { plan != nil }
    var current: WatchPlanWorkout.Exercise? {
        guard let plan, plan.exercises.indices.contains(exerciseIndex) else { return nil }
        return plan.exercises[exerciseIndex]
    }
    var isFinished: Bool { plan != nil && current == nil }
    var setsDone: Int { done.values.reduce(0) { $0 + $1.count } }

    func start(_ workout: WatchPlanWorkout) {
        plan = workout
        exerciseIndex = 0
        setIndex = 0
        done = [:]
        startedAt = Date()
        load()
        WorkoutManager.shared.start(activity: .traditionalStrengthTraining, mirror: false, title: workout.name)
    }

    private func load() {
        guard let e = current else { return }
        // Keep what she used on the last set of this move.
        if let last = done[exerciseIndex]?.last {
            weight = last.weight
            reps = last.reps
        } else {
            weight = e.weight
            reps = e.reps
        }
    }

    var step: Double { plan?.metric == true ? 1 : 2.5 }

    func doneSet() {
        guard let e = current else { return }
        done[exerciseIndex, default: []].append(.init(weight: weight, reps: reps, at: Date()))
        WKInterfaceDevice.current().play(.success)
        if setIndex + 1 < e.sets {
            setIndex += 1
            if e.rest > 0 { WorkoutManager.shared.startRest(seconds: e.rest) }
        } else {
            exerciseIndex += 1
            setIndex = 0
            if current != nil, e.rest > 0 { WorkoutManager.shared.startRest(seconds: e.rest) }
        }
        load()
    }

    func skipExercise() {
        guard current != nil else { return }
        exerciseIndex += 1
        setIndex = 0
        load()
    }

    /// Ends the Health workout and queues the sets for the phone.
    func finish() {
        guard let plan, let startedAt else { reset(); return }
        let metrics = WorkoutManager.shared.metrics
        let exercises = plan.exercises.enumerated().map { i, e in
            WatchFinishedWorkout.Done(planItemID: e.id, exerciseID: e.exerciseID, name: e.name, rest: e.rest, sets: done[i] ?? [])
        }
        if exercises.contains(where: { !$0.sets.isEmpty }) {
            WaterLink.shared.send(finished: WatchFinishedWorkout(
                dayID: plan.dayID, name: plan.name, startedAt: startedAt, endedAt: Date(), metric: plan.metric,
                activeCalories: metrics.activeCalories, averageHeartRate: metrics.averageHeartRate, exercises: exercises))
        }
        WorkoutManager.shared.end()
        reset()
    }

    private func reset() {
        plan = nil
        startedAt = nil
        done = [:]
    }
}
