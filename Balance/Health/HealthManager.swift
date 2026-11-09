import Foundation
import HealthKit
import Observation

/// Talks to Apple Health. Everything goes straight between this phone and Health;
/// nothing is sent anywhere else.
@Observable
final class HealthManager {
    static let shared = HealthManager()

    let store = HKHealthStore()
    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }
    /// Set by Settings / onboarding. When off, nothing is read or written.
    var isEnabled = false

    private init() {}

    private let nutritionTypes: [HKQuantityTypeIdentifier] = [
        .dietaryEnergyConsumed, .dietaryProtein, .dietaryCarbohydrates, .dietaryFatTotal,
        .dietaryFiber, .dietarySugar, .dietarySodium,
    ]

    private var shareTypes: Set<HKSampleType> {
        var set = Set<HKSampleType>(nutritionTypes.map { HKQuantityType($0) })
        set.insert(HKQuantityType(.bodyMass))
        set.insert(HKQuantityType(.activeEnergyBurned))
        set.insert(HKObjectType.workoutType())
        return set
    }

    private var readTypes: Set<HKObjectType> {
        var set = Set<HKObjectType>(shareTypes.map { $0 as HKObjectType })
        set.insert(HKQuantityType(.stepCount))
        set.insert(HKQuantityType(.heartRate))
        return set
    }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            return true
        } catch {
            return false
        }
    }

    // MARK: Food

    func save(food entry: FoodEntry) {
        guard isEnabled, isAvailable else { return }
        let id = entry.id.uuidString
        let date = entry.loggedAt
        let metadata: [String: Any] = [
            HKMetadataKeySyncIdentifier: id,
            HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970),
            HKMetadataKeyFoodType: entry.name,
        ]
        func sample(_ type: HKQuantityTypeIdentifier, _ unit: HKUnit, _ value: Double) -> HKQuantitySample? {
            guard value > 0 else { return nil }
            return HKQuantitySample(type: HKQuantityType(type), quantity: HKQuantity(unit: unit, doubleValue: value),
                                    start: date, end: date, metadata: [HKMetadataKeyFoodType: entry.name])
        }
        let samples = [
            sample(.dietaryEnergyConsumed, .kilocalorie(), entry.kcal),
            sample(.dietaryProtein, .gram(), entry.protein),
            sample(.dietaryCarbohydrates, .gram(), entry.carbs),
            sample(.dietaryFatTotal, .gram(), entry.fat),
            sample(.dietaryFiber, .gram(), entry.fiber),
            sample(.dietarySugar, .gram(), entry.sugar),
            sample(.dietarySodium, .gramUnit(with: .milli), entry.sodiumMg),
        ].compactMap { $0 }
        guard !samples.isEmpty else { return }
        let correlation = HKCorrelation(type: HKCorrelationType(.food), start: date, end: date,
                                        objects: Set(samples), metadata: metadata)
        Task {
            // Saving with the same sync identifier replaces an earlier version.
            await deleteFood(id: entry.id)
            try? await store.save(correlation)
        }
    }

    func deleteFood(id: UUID) async {
        guard isEnabled, isAvailable else { return }
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id.uuidString])
        let found: [HKCorrelation] = await withCheckedContinuation { cont in
            let query = HKSampleQuery(sampleType: HKCorrelationType(.food), predicate: predicate, limit: 10, sortDescriptors: nil) { _, results, _ in
                cont.resume(returning: (results as? [HKCorrelation]) ?? [])
            }
            store.execute(query)
        }
        for correlation in found {
            let objects: [HKObject] = [correlation] + Array(correlation.objects)
            try? await store.delete(objects)
        }
    }

    // MARK: Weight

    func save(weight entry: WeightEntry) {
        guard isEnabled, isAvailable, !entry.fromHealth else { return }
        let sample = HKQuantitySample(
            type: HKQuantityType(.bodyMass), quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: entry.kg),
            start: entry.date, end: entry.date,
            metadata: [HKMetadataKeySyncIdentifier: entry.id.uuidString, HKMetadataKeySyncVersion: Int(Date().timeIntervalSince1970)])
        Task { try? await store.save(sample) }
    }

    func deleteWeight(id: UUID) {
        guard isEnabled, isAvailable else { return }
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeySyncIdentifier, allowedValues: [id.uuidString])
        Task { _ = try? await store.deleteObjects(of: HKQuantityType(.bodyMass), predicate: predicate) }
    }

    /// Most recent weight in Health (from a smart scale, another app, etc.).
    func latestWeight() async -> (kg: Double, date: Date)? {
        guard isEnabled, isAvailable else { return nil }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: nil)],
            sortDescriptors: [SortDescriptor(\.endDate, order: .reverse)], limit: 1)
        guard let sample = try? await descriptor.result(for: store).first else { return nil }
        return (sample.quantity.doubleValue(for: .gramUnit(with: .kilo)), sample.endDate)
    }

    // MARK: Activity

    func sum(_ type: HKQuantityTypeIdentifier, unit: HKUnit, on day: Date) async -> Double {
        guard isEnabled, isAvailable else { return 0 }
        let start = day.startOfDay
        let predicate = HKQuery.predicateForSamples(withStart: start, end: start.adding(days: 1))
        let descriptor = HKStatisticsQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(type), predicate: predicate), options: .cumulativeSum)
        let stats = try? await descriptor.result(for: store)
        return stats?.sumQuantity()?.doubleValue(for: unit) ?? 0
    }

    func activeCalories(on day: Date) async -> Double { await sum(.activeEnergyBurned, unit: .kilocalorie(), on: day) }
    func steps(on day: Date) async -> Double { await sum(.stepCount, unit: .count(), on: day) }

    // MARK: Workouts

    /// Saves a workout that was tracked on the phone only (the watch saves its own).
    func save(workout: Workout, estimatedCalories: Double) {
        guard isEnabled, isAvailable, let end = workout.endedAt else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        let start = workout.startedAt
        let name = workout.name
        Task {
            do {
                try await builder.beginCollection(at: start)
                if estimatedCalories > 0 {
                    let energy = HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                                  quantity: HKQuantity(unit: .kilocalorie(), doubleValue: estimatedCalories),
                                                  start: start, end: end)
                    try await builder.addSamples([energy])
                }
                try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Balance", "BalanceWorkoutName": name])
                try await builder.endCollection(at: end)
                _ = try await builder.finishWorkout()
            } catch {
                builder.discardWorkout()
            }
        }
    }

    /// Opens the workout app on her Apple Watch.
    func startWatchWorkout() {
        guard isEnabled, isAvailable else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining
        config.locationType = .indoor
        store.startWatchApp(with: config) { _, _ in }
    }
}
