import Foundation
import Observation
import UIKit
import UserNotifications

/// Rest countdown between sets. Alerts with a buzz in the app,
/// or a notification if the phone is locked.
@Observable
final class RestTimer {
    static let shared = RestTimer()

    private(set) var endsAt: Date?
    private(set) var total: TimeInterval = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    private let notificationID = "rest-timer"

    var remaining: TimeInterval? {
        guard let endsAt else { return nil }
        let left = endsAt.timeIntervalSinceNow
        return left > 0 ? left : nil
    }

    var progress: Double {
        guard let remaining, total > 0 else { return 0 }
        return remaining / total
    }

    func start(seconds: Int) {
        guard seconds > 0 else { stop(); return }
        total = TimeInterval(seconds)
        schedule(until: Date().addingTimeInterval(total))
    }

    func adjust(by seconds: TimeInterval) {
        guard let endsAt else { return }
        let newEnd = endsAt.addingTimeInterval(seconds)
        if newEnd.timeIntervalSinceNow <= 0 { stop(); return }
        total = max(total + seconds, newEnd.timeIntervalSinceNow)
        schedule(until: newEnd)
    }

    func stop() {
        task?.cancel()
        endsAt = nil
        Task { @MainActor in LiveActivities.workoutRest(until: nil) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
    }

    private func schedule(until end: Date) {
        endsAt = end
        Task { @MainActor in LiveActivities.workoutRest(until: end) }
        task?.cancel()
        task = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow))
            guard !Task.isCancelled, let self else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            self.endsAt = nil
            LiveActivities.workoutRest(until: nil)
        }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Rest's over"
            content.body = "Time for your next set."
            content.sound = .default
            content.interruptionLevel = .timeSensitive
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow), repeats: false)
            center.add(UNNotificationRequest(identifier: self.notificationID, content: content, trigger: trigger))
        }
    }
}
