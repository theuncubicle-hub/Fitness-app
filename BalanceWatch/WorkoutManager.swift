import Foundation
import HealthKit
import Observation

/// Runs the workout on the watch: heart rate, calories, and sharing them with the phone.
@Observable
final class WorkoutManager: NSObject, HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    static let shared = WorkoutManager()

    let store = HKHealthStore()
    private(set) var state: HKWorkoutSessionState = .notStarted
    private(set) var metrics = LiveMetrics()
    private(set) var title = "Strength"
    private(set) var startDate: Date?
    private(set) var savedSummary: LiveMetrics?
    var lastError: String?

    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?

    var isRunning: Bool { state == .running || state == .paused }

    func requestAuthorization() async {
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        try? await store.requestAuthorization(toShare: share, read: read)
    }

    func start(activity: HKWorkoutActivityType = .traditionalStrengthTraining) {
        let config = HKWorkoutConfiguration()
        config.activityType = activity
        config.locationType = .indoor
        start(configuration: config)
    }

    func start(configuration: HKWorkoutConfiguration) {
        guard session == nil else { return }
        Task { @MainActor in
            await requestAuthorization()
            do {
                let session = try HKWorkoutSession(healthStore: store, configuration: configuration)
                let builder = session.associatedWorkoutBuilder()
                builder.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: configuration)
                session.delegate = self
                builder.delegate = self
                self.session = session
                self.builder = builder
                self.metrics = LiveMetrics()
                self.savedSummary = nil
                let start = Date()
                self.startDate = start
                session.startActivity(with: start)
                try await builder.beginCollection(at: start)
                // Let the iPhone show live numbers and end the workout from there.
                try? await session.startMirroringToCompanionDevice()
            } catch {
                self.lastError = "Couldn't start the workout."
                self.reset()
            }
        }
    }

    func clearSummary() { savedSummary = nil }

    func pause() { session?.pause() }
    func resume() { session?.resume() }

    func end() {
        session?.stopActivity(with: .now)
        session?.end()
    }

    private func reset() {
        session = nil
        builder = nil
        startDate = nil
        state = .notStarted
    }

    private func send(_ message: LiveWorkoutMessage) {
        guard let session, let data = message.encoded() else { return }
        session.sendToRemoteWorkoutSession(data: data) { _, _ in }
    }

    func elapsed(at date: Date) -> TimeInterval { builder?.elapsedTime(at: date) ?? 0 }

    // MARK: HKWorkoutSessionDelegate

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async { self.state = toState }
        guard toState == .ended, let builder else { return }
        Task { @MainActor in
            do {
                try await builder.endCollection(at: date)
                let workout = try await builder.finishWorkout()
                var summary = self.metrics
                if let energy = workout?.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity() {
                    summary.activeCalories = energy.doubleValue(for: .kilocalorie())
                }
                summary.elapsed = builder.elapsedTime
                self.savedSummary = summary
            } catch {
                self.lastError = "The workout couldn't be saved to Health."
            }
            self.reset()
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        DispatchQueue.main.async { self.lastError = error.localizedDescription }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for item in data {
            switch LiveWorkoutMessage.decode(item) {
            case .endRequested?: DispatchQueue.main.async { self.end() }
            case .title(let name)?: DispatchQueue.main.async { self.title = name }
            default: break
            }
        }
    }

    // MARK: HKLiveWorkoutBuilderDelegate

    func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}

    func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        var updated = metrics
        for type in collectedTypes {
            guard let quantityType = type as? HKQuantityType, let stats = workoutBuilder.statistics(for: quantityType) else { continue }
            if quantityType == HKQuantityType(.heartRate) {
                let bpm = HKUnit.count().unitDivided(by: .minute())
                updated.heartRate = stats.mostRecentQuantity()?.doubleValue(for: bpm) ?? updated.heartRate
                updated.averageHeartRate = stats.averageQuantity()?.doubleValue(for: bpm) ?? updated.averageHeartRate
            } else if quantityType == HKQuantityType(.activeEnergyBurned) {
                updated.activeCalories = stats.sumQuantity()?.doubleValue(for: .kilocalorie()) ?? updated.activeCalories
            }
        }
        updated.elapsed = workoutBuilder.elapsedTime
        DispatchQueue.main.async {
            self.metrics = updated
            self.send(.metrics(updated))
        }
    }
}
