import Foundation
import HealthKit
import Observation
import WatchKit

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
    /// The next set the phone says is up, e.g. "Goblet squat · Set 2 · 25 lb × 10".
    private(set) var nextUp: String?
    /// A countdown running on the phone (rest, warm-up or cool-down step).
    private(set) var countdownLabel = ""
    private(set) var countdownEnd: Date?
    @ObservationIgnored private var countdownTask: Task<Void, Never>?

    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?

    var isRunning: Bool { state == .running || state == .paused }

    func requestAuthorization() async {
        let share: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned)]
        let read: Set<HKObjectType> = [HKQuantityType(.heartRate), HKQuantityType(.activeEnergyBurned), HKObjectType.workoutType()]
        try? await store.requestAuthorization(toShare: share, read: read)
    }

    func start(activity: HKWorkoutActivityType = .traditionalStrengthTraining, mirror: Bool = true, title: String? = nil) {
        let config = HKWorkoutConfiguration()
        config.activityType = activity
        config.locationType = .indoor
        if let title { self.title = title }
        start(configuration: config, mirror: mirror)
    }

    /// Rest timer for workouts run on the watch alone. Taps in the last 5 seconds, buzzes at zero.
    func startRest(seconds: Int) {
        setCountdown(label: "Rest", until: Date().addingTimeInterval(TimeInterval(seconds)))
    }

    func clearRest() { setCountdown(label: "", until: nil) }

    func start(configuration: HKWorkoutConfiguration, mirror: Bool = true) {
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
                // Plan workouts run on the watch alone and sync when they're done.
                if mirror { try? await session.startMirroringToCompanionDevice() }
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

    /// "Done set" on the watch: the phone checks off the set and starts rest.
    func completeSet() {
        WKInterfaceDevice.current().play(.click)
        send(.completeSet)
    }

    func skipRest() {
        send(.skipRest)
        setCountdown(label: "", until: nil)
    }

    /// Beeps with a tap at 5, 4, 3, 2 and 1 seconds left, then a longer one at zero.
    private func setCountdown(label: String, until end: Date?) {
        countdownTask?.cancel()
        countdownLabel = label
        countdownEnd = end
        guard let end else { return }
        countdownTask = Task { @MainActor [weak self] in
            var lastBeep = Int.max
            while !Task.isCancelled {
                let left = end.timeIntervalSinceNow
                if left <= 0 { break }
                let whole = Int(left.rounded(.up))
                if whole <= 5 && whole < lastBeep {
                    lastBeep = whole
                    WKInterfaceDevice.current().play(.click)
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled, let self else { return }
            if end.timeIntervalSinceNow > -1.5 {
                WKInterfaceDevice.current().play(.notification)
            }
            if self.countdownEnd == end { self.countdownEnd = nil }
        }
    }

    private func reset() {
        countdownTask?.cancel()
        countdownEnd = nil
        nextUp = nil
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
            case .nextUp(let label)?: DispatchQueue.main.async { self.nextUp = label }
            case .countdown(let label, let until)?:
                Task { @MainActor in self.setCountdown(label: label, until: until) }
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
