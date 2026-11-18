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

    static func startWorkout(name: String) {
        workoutStart = Date()
        workoutName = name
        start(name: name, kind: "workout", state: .init(phase: "Lifting", phaseKey: "lift", title: name, startedAt: Date(),
                                                        endsAt: nil, detail: "Workout in progress", steps: nil, progress: 0))
    }

    static func workoutRest(until end: Date?) {
        guard let started = workoutStart else { return }
        if let end {
            update(.init(phase: "Rest", phaseKey: "rest", title: workoutName, startedAt: started, endsAt: end,
                         detail: "Next set when the timer ends", steps: nil, progress: 0))
        } else {
            update(.init(phase: "Lifting", phaseKey: "lift", title: workoutName, startedAt: started, endsAt: nil,
                         detail: "Workout in progress", steps: nil, progress: 0))
        }
    }

    static func endWorkout() {
        workoutStart = nil
        end()
    }
}
