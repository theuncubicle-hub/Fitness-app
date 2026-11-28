import Foundation
import SwiftData

/// Checks off sets from outside the workout screen: the Apple Watch and the Lock Screen "Done set" button.
@MainActor
enum WorkoutRemote {
    static var container: ModelContainer?

    static func setUp(_ container: ModelContainer) {
        self.container = container
        WorkoutIntentBridge.completeSet = { completeNextSet() }
    }

    private static var context: ModelContext? { container?.mainContext }

    /// The workout in progress whose clock has started.
    static func activeWorkout() -> Workout? {
        guard let context else { return nil }
        let running = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt == nil }))) ?? []
        return running.filter(\.clockStarted).max { $0.startedAt < $1.startedAt }
    }

    /// The first set that isn't checked off yet, in workout order.
    static func nextSet(in workout: Workout) -> (exercise: WorkoutExercise, set: WorkoutSet, number: Int)? {
        for exercise in workout.orderedExercises {
            let sets = exercise.orderedSets
            if let i = sets.firstIndex(where: { !$0.isDone }) {
                let number = sets[...i].filter { $0.kind == .normal }.count
                return (exercise, sets[i], max(1, number))
            }
        }
        return nil
    }

    /// Checks off the next set (using last time's numbers for empty fields) and starts rest.
    static func completeNextSet() {
        guard let context, let workout = activeWorkout(), let next = nextSet(in: workout) else { return }
        let set = next.set
        if set.weightKg == 0 || set.reps == 0 {
            let previous = WorkoutActions.previousSets(for: next.exercise.exerciseID, excluding: workout, in: context)
            let index = next.exercise.orderedSets.firstIndex { $0 === set } ?? 0
            if index < previous.count {
                if set.weightKg == 0 { set.weightKg = previous[index].weightKg }
                if set.reps == 0 { set.reps = previous[index].reps }
            }
        }
        set.isDone = true
        set.completedAt = Date()
        try? context.save()
        Haptics.success()
        if next.exercise.restSeconds > 0 { RestTimer.shared.start(seconds: next.exercise.restSeconds) }
        syncWatch()
    }

    /// Short description of the next set for the watch and Lock Screen.
    static func nextLabel(metric: Bool? = nil) -> String? {
        guard let workout = activeWorkout(), let next = nextSet(in: workout) else { return nil }
        let useMetric = metric ?? ((try? context?.fetch(FetchDescriptor<UserProfile>()).first?.usesMetric) ?? false)
        var parts = [next.exercise.name, next.set.kind == .normal ? "Set \(next.number)" : next.set.kind.label]
        if next.set.weightKg > 0 && next.set.reps > 0 {
            parts.append("\(Units.liftValue(next.set.weightKg, metric: useMetric).clean) × \(next.set.reps)")
        } else if next.set.reps > 0 {
            parts.append("\(next.set.reps) reps")
        }
        return parts.joined(separator: " · ")
    }

    /// Sends the next set to the watch and the Lock Screen.
    static func syncWatch() {
        let label = nextLabel()
        WatchLink.shared.send(.nextUp(label))
        LiveActivities.workoutNext(label)
    }
}
