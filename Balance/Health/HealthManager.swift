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
        set.insert(HKQuantityType(.distanceWalkingRunning))
        set.insert(HKObjectType.workoutType())
        return set
    }

    private var readTypes: Set<HKObjectType> {
        var set = Set<HKObjectType>(shareTypes.map { $0 as HKObjectType })
        set.insert(HKQuantityType(.stepCount))
        set.insert(HKQuantityType(.heartRate))
        set.insert(HKQuantityType(.distanceCycling))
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

    /// Steps per day for the last `days` days, keyed "yyyy-MM-dd".
    func dailySteps(days: Int) async -> [String: Int] {
        guard isEnabled, isAvailable else { return [:] }
        let end = Date()
        let start = end.startOfDay.adding(days: -(days - 1))
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: predicate),
            options: .cumulativeSum, anchorDate: start, intervalComponents: DateComponents(day: 1))
        guard let collection = try? await descriptor.result(for: store) else { return [:] }
        var out: [String: Int] = [:]
        collection.enumerateStatistics(from: start, to: end) { stats, _ in
            out[Walking.key(stats.startDate)] = Int(stats.sumQuantity()?.doubleValue(for: .count()) ?? 0)
        }
        return out
    }

    /// Wakes the app when new steps arrive so widgets stay current.
    func watchSteps(onChange: @escaping () -> Void) {
        guard isEnabled, isAvailable else { return }
        let type = HKQuantityType(.stepCount)
        let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, _ in
            onChange()
            completion()
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: type, frequency: .hourly) { _, _ in }
    }

    /// Saves a phone-tracked guided walk (the watch saves its own when it's used).
    func saveWalk(start: Date, end: Date, distanceM: Double, kcal: Double, indoor: Bool, name: String,
                  activity: HKWorkoutActivityType = .walking) {
        guard isEnabled, isAvailable, end > start else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = activity
        config.locationType = indoor ? .indoor : .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        Task {
            do {
                try await builder.beginCollection(at: start)
                var samples: [HKSample] = []
                if kcal > 0 {
                    samples.append(HKQuantitySample(type: HKQuantityType(.activeEnergyBurned),
                                                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end))
                }
                if distanceM > 0 && activity == .walking {
                    samples.append(HKQuantitySample(type: HKQuantityType(.distanceWalkingRunning),
                                                    quantity: HKQuantity(unit: .meter(), doubleValue: distanceM), start: start, end: end))
                }
                if !samples.isEmpty { try await builder.addSamples(samples) }
                try await builder.addMetadata([HKMetadataKeyWorkoutBrandName: "Balance", "BalanceWorkoutName": name])
                try await builder.endCollection(at: end)
                _ = try await builder.finishWorkout()
            } catch {
                builder.discardWorkout()
            }
        }
    }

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
    /// A cardio workout saved to Health by another app or the Watch's Workout app.
    struct CardioItem: Identifiable, Hashable {
        let id: UUID
        let name: String
        let symbol: String
        let start: Date
        let minutes: Double
        let distanceM: Double
        let kcal: Double
    }

    /// Walks, runs, rides and other cardio from the last `days` days that didn't come from Balance.
    func recentCardio(days: Int = 90) async -> [CardioItem] {
        guard isEnabled, isAvailable else { return [] }
        let start = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let predicate = HKQuery.predicateForSamples(withStart: start, end: Date())
        let descriptor = HKSampleQueryDescriptor(predicates: [.workout(predicate)],
                                                 sortDescriptors: [SortDescriptor(\.startDate, order: .reverse)], limit: 200)
        guard let results = try? await descriptor.result(for: store) else { return [] }
        let mine = Bundle.main.bundleIdentifier ?? ""
        return results.compactMap { w -> CardioItem? in
            if w.sourceRevision.source.bundleIdentifier.hasPrefix(mine) { return nil }
            let type = w.workoutActivityType
            if [.traditionalStrengthTraining, .functionalStrengthTraining, .coreTraining, .flexibility, .yoga, .pilates, .mindAndBody, .cooldown].contains(type) { return nil }
            let (name, symbol): (String, String) = {
                switch type {
                case .walking: return ("Walk", "figure.walk")
                case .running: return ("Run", "figure.run")
                case .cycling: return ("Ride", "figure.outdoor.cycle")
                case .hiking: return ("Hike", "figure.hiking")
                case .swimming: return ("Swim", "figure.pool.swim")
                case .elliptical: return ("Elliptical", "figure.elliptical")
                case .rowing: return ("Row", "figure.rower")
                case .stairClimbing, .stairs: return ("Stairs", "figure.stairs")
                case .highIntensityIntervalTraining: return ("HIIT", "figure.highintensity.intervaltraining")
                case .dance: return ("Dance", "figure.dance")
                default: return ("Cardio", "heart.circle")
                }
            }()
            let dist = w.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?.doubleValue(for: .meter())
                ?? w.statistics(for: HKQuantityType(.distanceCycling))?.sumQuantity()?.doubleValue(for: .meter()) ?? 0
            let kcal = w.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
            return CardioItem(id: w.uuid, name: name, symbol: symbol, start: w.startDate, minutes: w.duration / 60, distanceM: dist, kcal: kcal)
        }
    }

    func startWatchWorkout(activity: HKWorkoutActivityType = .traditionalStrengthTraining, indoor: Bool = true) {
        guard isEnabled, isAvailable else { return }
        let config = HKWorkoutConfiguration()
        config.activityType = activity
        config.locationType = indoor ? .indoor : .outdoor
        store.startWatchApp(with: config) { _, _ in }
    }
}
