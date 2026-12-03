import Foundation
import SwiftData

/// Copies her next planned workout to the Apple Watch and brings back workouts she did on the watch alone.
@MainActor
enum WatchPlanSync {
    private static var container: ModelContainer?

    static func setUp(_ container: ModelContainer) {
        self.container = container
        WaterLink.shared.onWorkout = { finished in importWorkout(finished) }
        Task { try? await Task.sleep(for: .seconds(2)); publish() }
    }

    static func publish() {
        guard let context = container?.mainContext else { return }
        let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first
        let metric = profile?.usesMetric ?? false
        guard let plan = Coach.plan(in: context), let day = plan.nextDay, !day.isActive else {
            WaterLink.shared.publish(workout: nil)
            return
        }
        let phase = ProgramPhase.position(plan: plan).phase
        let exercises = day.items.map { raw -> WatchPlanWorkout.Exercise in
            let item = phase.adjust(raw)
            let timed = CoachLibrary.shared.exercise(item.exerciseID)?.isTimed ?? false
            let weight = metric ? item.weightKg : (item.weightKg * 2.20462 * 2).rounded() / 2
            return .init(id: item.id, exerciseID: item.exerciseID,
                         name: ExerciseLibrary.shared.exercise(item.exerciseID)?.name ?? "Exercise",
                         sets: max(1, item.sets), reps: item.repLow, weight: weight, rest: item.rest, timed: timed)
        }
        WaterLink.shared.publish(workout: WatchPlanWorkout(dayID: day.id, name: day.name, focus: day.focus,
                                                           metric: metric, exercises: exercises))
    }

    /// Saves a watch-only workout like any other, then lets the coach learn from it.
    static func importWorkout(_ w: WatchFinishedWorkout) {
        guard let context = container?.mainContext else { return }
        let start = w.startedAt
        let existing = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.startedAt == start }))) ?? []
        guard existing.isEmpty, w.exercises.contains(where: { !$0.sets.isEmpty }) else { return }
        let plan = Coach.plan(in: context)
        let phase = ProgramPhase.position(plan: plan, at: w.startedAt).phase
        let items = plan?.days.flatMap(\.items) ?? []

        let workout = Workout(name: w.name)
        workout.startedAt = w.startedAt
        workout.endedAt = w.endedAt
        workout.planDayID = w.dayID
        workout.recordedByWatch = true
        workout.activeCalories = w.activeCalories
        workout.averageHeartRate = w.averageHeartRate
        workout.clockStarted = true
        context.insert(workout)
        for (order, e) in w.exercises.enumerated() where !e.sets.isEmpty {
            let we = WorkoutExercise(exerciseID: e.exerciseID, name: e.name, order: order, restSeconds: e.rest)
            we.planItemID = e.planItemID
            if let item = items.first(where: { $0.id == e.planItemID }).map(phase.adjust) {
                we.repLow = item.repLow
                we.repHigh = item.repHigh
            }
            context.insert(we)
            we.workout = workout
            for (i, s) in e.sets.enumerated() {
                let kg = w.metric ? s.weight : s.weight / 2.20462
                let set = WorkoutSet(order: i, weightKg: kg, reps: s.reps)
                set.isDone = true
                set.completedAt = s.at
                context.insert(set)
                set.exercise = we
            }
        }
        try? context.save()
        if let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first {
            Coach.learn(from: workout, profile: profile, context: context)
        }
        try? context.save()
        publish()
    }
}
