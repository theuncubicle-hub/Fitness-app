import Foundation
import SwiftData

/// Starting, filling and finishing workouts.
enum WorkoutActions {
    /// Last finished sets for an exercise, newest workout first.
    static func previousSets(for exerciseID: String, excluding workout: Workout? = nil, in context: ModelContext) -> [WorkoutSet] {
        let id = exerciseID
        let found = (try? context.fetch(FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.exerciseID == id }))) ?? []
        let finished = found
            .filter { $0.workout?.endedAt != nil && $0.workout?.id != workout?.id && $0.sets.contains(where: \.isDone) }
            .sorted { ($0.workout?.startedAt ?? .distantPast) > ($1.workout?.startedAt ?? .distantPast) }
        return finished.first?.orderedSets.filter(\.isDone) ?? []
    }

    @discardableResult
    static func start(routine: Routine?, in context: ModelContext) -> Workout {
        let workout = Workout(name: routine?.name ?? defaultName())
        workout.routineID = routine?.id
        workout.clockStarted = false
        context.insert(workout)
        if let routine {
            routine.lastPerformed = Date()
            for item in routine.orderedItems {
                add(exerciseID: item.exerciseID, to: workout, sets: item.setCount, reps: item.targetReps,
                    rest: item.restSeconds, in: context)
            }
        }
        WatchLink.shared.send(title: workout.name)
        return workout
    }

    /// Starts the clock when she taps Start on the Ready screen.
    static func beginClock(_ workout: Workout) {
        guard !workout.clockStarted else { return }
        workout.startedAt = Date()
        workout.clockStarted = true
        workout.pausedAt = nil
        workout.pausedSeconds = 0
        HealthManager.shared.startWatchWorkout()
        let activityName = workout.name
        Task { @MainActor in LiveActivities.startWorkout(name: activityName) }
        WatchLink.shared.send(title: workout.name)
    }

    static func pause(_ workout: Workout) {
        guard workout.clockStarted, workout.pausedAt == nil else { return }
        workout.pausedAt = Date()
    }

    static func resume(_ workout: Workout) {
        guard let paused = workout.pausedAt else { return }
        workout.pausedSeconds += Date().timeIntervalSince(paused)
        workout.pausedAt = nil
    }

    static func add(exerciseID: String, to workout: Workout, sets: Int = 3, reps: Int = 10, rest: Int = 90,
                    in context: ModelContext) {
        let custom = (try? context.fetch(FetchDescriptor<CustomExercise>())) ?? []
        let info = ExerciseLibrary.shared.exercise(exerciseID, custom: custom)
        let we = WorkoutExercise(exerciseID: exerciseID, name: info?.name ?? "Exercise",
                                 order: (workout.exercises.map(\.order).max() ?? -1) + 1, restSeconds: rest)
        context.insert(we)
        we.workout = workout
        let previous = previousSets(for: exerciseID, excluding: workout, in: context)
        let timeBased = ActivityCatalog.isTimeBased(info)
        for i in 0..<(timeBased ? 1 : max(1, sets)) {
            let prev = i < previous.count ? previous[i] : previous.last
            let set = WorkoutSet(order: i, weightKg: timeBased ? 0 : prev?.weightKg ?? 0, reps: timeBased ? 0 : prev?.reps ?? reps)
            if timeBased { set.durationSeconds = prev?.durationSeconds ?? 0; set.distanceMeters = prev?.distanceMeters ?? 0 }
            context.insert(set)
            set.exercise = we
        }
    }

    /// Replaces an exercise with another, keeping its place, sets done so far and superset.
    static func swap(_ exercise: WorkoutExercise, to id: String, in context: ModelContext) {
        exercise.exerciseID = id
        exercise.name = ExerciseLibrary.shared.exercise(id)?.name ?? exercise.name
        for s in exercise.sets where !s.isDone { s.weightKg = 0; s.reps = 0 }
        exercise.planItemID = ""
        try? context.save()
    }

    static func addSet(to exercise: WorkoutExercise, in context: ModelContext) {
        let last = exercise.orderedSets.last
        let set = WorkoutSet(order: (last?.order ?? -1) + 1, weightKg: last?.weightKg ?? 0, reps: last?.reps ?? 10)
        context.insert(set)
        set.exercise = exercise
    }

    /// Ends the workout, keeps only completed sets and saves to Apple Health.
    static func finish(_ workout: Workout, bodyWeightKg: Double, in context: ModelContext) {
        RestTimer.shared.stop()
        Task { @MainActor in LiveActivities.endWorkout() }
        for exercise in workout.exercises {
            for set in exercise.sets where !set.isDone { context.delete(set) }
            if !exercise.sets.contains(where: \.isDone) { context.delete(exercise) }
        }
        resume(workout)
        let now = Date()
        if !workout.clockStarted {
            // She never tapped Start: use her first checked-off set as the start time.
            let first = workout.completedSets.compactMap(\.completedAt).min()
            workout.startedAt = min(first ?? now, now)
            workout.clockStarted = true
        }
        workout.endedAt = now
        let watch = WatchLink.shared
        if workout.recordedByWatch {
            // The watch saves this workout to Apple Health itself.
            workout.activeCalories = watch.metrics.activeCalories
            workout.averageHeartRate = watch.metrics.averageHeartRate
            watch.endWatchWorkout()
        } else {
            // Rough estimate for lifting: about 4.5 METs.
            let hours = workout.duration / 3600
            workout.activeCalories = 4.5 * bodyWeightKg * hours
            if watch.isConnected { watch.endWatchWorkout() }
            HealthManager.shared.save(workout: workout, estimatedCalories: workout.activeCalories)
        }
        try? context.save()
    }

    static func discard(_ workout: Workout, in context: ModelContext) {
        RestTimer.shared.stop()
        Task { @MainActor in LiveActivities.endWorkout() }
        if WatchLink.shared.isConnected { WatchLink.shared.endWatchWorkout() }
        context.delete(workout)
        try? context.save()
    }

    private static func defaultName() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 4..<12: return "Morning Workout"
        case 12..<17: return "Afternoon Workout"
        default: return "Evening Workout"
        }
    }
}
