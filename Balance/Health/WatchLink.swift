import Foundation
import HealthKit
import Observation

/// Receives the live workout running on her Apple Watch (heart rate, calories),
/// and can end it from the phone.
@Observable
final class WatchLink: NSObject, HKWorkoutSessionDelegate {
    static let shared = WatchLink()

    private(set) var isConnected = false
    private(set) var metrics = LiveMetrics()
    /// Set when the watch starts a workout while no workout is open on the phone.
    var watchStartedWorkout = false
    @ObservationIgnored private var session: HKWorkoutSession?

    func activate() {
        HealthManager.shared.store.workoutSessionMirroringStartHandler = { [weak self] session in
            DispatchQueue.main.async {
                guard let self else { return }
                self.session = session
                session.delegate = self
                self.metrics = LiveMetrics()
                self.isConnected = true
                self.watchStartedWorkout = true
                // Catch the watch up on what's next.
                Task { @MainActor in try? await Task.sleep(for: .seconds(1)); WorkoutRemote.syncWatch() }
            }
        }
    }

    /// Phone finished or discarded the workout: ask the watch to end and save its part.
    func endWatchWorkout() {
        guard let session else { return }
        if let data = LiveWorkoutMessage.endRequested.encoded() {
            session.sendToRemoteWorkoutSession(data: data) { _, _ in }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.session?.stopActivity(with: .now)
            self?.session?.end()
        }
    }

    func send(title: String) { send(.title(title)) }

    /// Tells the watch what's next and whether a countdown is running.
    func send(_ message: LiveWorkoutMessage) {
        guard let session, let data = message.encoded() else { return }
        session.sendToRemoteWorkoutSession(data: data) { _, _ in }
    }

    // MARK: HKWorkoutSessionDelegate

    func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                        from fromState: HKWorkoutSessionState, date: Date) {
        DispatchQueue.main.async {
            if toState == .ended || toState == .stopped {
                self.isConnected = false
                self.session = nil
            }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {}

    func workoutSession(_ workoutSession: HKWorkoutSession, didReceiveDataFromRemoteWorkoutSession data: [Data]) {
        for item in data {
            switch LiveWorkoutMessage.decode(item) {
            case .metrics(let m)?:
                DispatchQueue.main.async { self.metrics = m }
            case .completeSet?:
                Task { @MainActor in WorkoutRemote.completeNextSet() }
            case .skipRest?:
                DispatchQueue.main.async { RestTimer.shared.stop() }
            default:
                break
            }
        }
    }

    func workoutSession(_ workoutSession: HKWorkoutSession, didDisconnectFromRemoteDeviceWithError error: Error?) {
        DispatchQueue.main.async { self.isConnected = false }
    }
}
