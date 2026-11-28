import ActivityKit
import Foundation
import SwiftData
import WidgetKit

/// Keeps the Home Screen and Lock Screen widgets up to date.
enum WidgetSync {
    @MainActor
    static func update(_ context: ModelContext) {
        guard let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first, profile.onboarded else { return }
        let weights = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let t = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        let start = Date().startOfDay
        let end = start.adding(days: 1)
        let food = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= start && $0.day < end }))) ?? []
        let walking = Walking.load(context)
        let plan = Coach.plan(in: context)
        let snapshot = WidgetSnapshot(
            date: Date(), budget: t.calories, eaten: Int(food.reduce(0) { $0 + $1.kcal }),
            protein: Int(food.reduce(0) { $0 + $1.protein }), proteinTarget: t.proteinG,
            carbs: Int(food.reduce(0) { $0 + $1.carbs }), carbsTarget: t.carbsG,
            fat: Int(food.reduce(0) { $0 + $1.fat }), fatTarget: t.fatG,
            steps: Walking.steps(on: Date(), walking), stepGoal: walking.stepGoal, streak: Walking.streak(walking),
            nextWorkout: plan?.nextDay?.name, nextFocus: plan?.nextDay?.focus,
            walksThisWeek: Walking.walksThisWeek(walking), walksTarget: walking.walksPerWeek,
            hideOnLockScreen: AppGroup.defaults.bool(forKey: AppGroup.hideOnLockKey))
        if snapshot != WidgetSnapshot.load() {
            snapshot.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Opens the screen a widget or control asked for, if any.
    static func takePendingRoute() -> AppRoute? {
        guard let raw = AppGroup.defaults.string(forKey: AppGroup.pendingRouteKey) else { return nil }
        AppGroup.defaults.removeObject(forKey: AppGroup.pendingRouteKey)
        return AppRoute(rawValue: raw)
    }
}

/// Starts, updates and ends the Live Activity on the Lock Screen and Dynamic Island.
@MainActor
enum LiveActivities {
    private static var current: Activity<WorkoutActivityAttributes>?

    static func start(name: String, kind: String, state: WorkoutActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        end()
        current = try? Activity.request(attributes: WorkoutActivityAttributes(name: name, kind: kind),
                                        content: .init(state: state, staleDate: nil), pushType: nil)
    }

    static func update(_ state: WorkoutActivityAttributes.ContentState) {
        guard let activity = current else { return }
        Task { await activity.update(.init(state: state, staleDate: nil)) }
    }

    static func end() {
        let all = Activity<WorkoutActivityAttributes>.activities
        current = nil
        Task {
            for a in all { await a.end(nil, dismissalPolicy: .immediate) }
        }
    }

    // Strength workouts

    static var workoutStart: Date?
    static var workoutName = ""
    /// The next set, shown under the timer with a "Done set" button.
    static var nextSet: String?

    static func startWorkout(name: String) {
        workoutStart = Date()
        workoutName = name
        nextSet = nil
        start(name: name, kind: "workout", state: liftState())
        WorkoutRemote.syncWatch()
    }

    private static func liftState() -> WorkoutActivityAttributes.ContentState {
        .init(phase: "Lifting", phaseKey: "lift", title: workoutName, startedAt: workoutStart ?? Date(),
              endsAt: nil, detail: nextSet.map { "Next: \($0)" } ?? "Workout in progress", steps: nil, progress: 0)
    }

    private static var resting: Date?

    static func workoutRest(until end: Date?) {
        guard let started = workoutStart else { return }
        resting = end
        if let end {
            update(.init(phase: "Rest", phaseKey: "rest", title: workoutName, startedAt: started, endsAt: end,
                         detail: nextSet.map { "Next: \($0)" } ?? "Next set when the timer ends", steps: nil, progress: 0))
        } else {
            update(liftState())
        }
    }

    static func workoutNext(_ label: String?) {
        nextSet = label
        guard workoutStart != nil else { return }
        if let resting, resting > Date() { workoutRest(until: resting) } else { update(liftState()) }
    }

    static func endWorkout() {
        workoutStart = nil
        end()
    }
}
