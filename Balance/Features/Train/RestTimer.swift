import Foundation
import Observation
import UIKit
import UserNotifications

/// Rest countdown between sets. Beeps for the last 5 seconds and a long beep at zero,
/// on the phone and the watch. If the phone is locked, a notification plays the same countdown.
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
        Task { @MainActor in
            LiveActivities.workoutRest(until: nil)
            WatchLink.shared.send(.countdown(label: "Rest", until: nil))
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [notificationID])
    }

    private func schedule(until end: Date) {
        endsAt = end
        Task { @MainActor in
            LiveActivities.workoutRest(until: end)
            WatchLink.shared.send(.countdown(label: "Rest", until: end))
        }
        task?.cancel()
        task = Task { @MainActor [weak self] in
            var lastBeep = Int.max
            while !Task.isCancelled {
                let left = end.timeIntervalSinceNow
                if left <= 0 { break }
                let whole = Int(left.rounded(.up))
                if whole <= 5 && whole < lastBeep {
                    lastBeep = whole
                    // In the app the phone beeps itself; when locked, the notification's sound covers it.
                    if UIApplication.shared.applicationState == .active { Beeper.shared.countdown(secondsLeft: whole) }
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard !Task.isCancelled, let self else { return }
            if UIApplication.shared.applicationState == .active && end.timeIntervalSinceNow > -1.5 { Beeper.shared.finish() }
            self.endsAt = nil
            LiveActivities.workoutRest(until: nil)
            WatchLink.shared.send(.countdown(label: "Rest", until: nil))
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [self.notificationID])
        }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [notificationID])
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let beeps = UserDefaults.standard.object(forKey: Beeper.enabledKey) as? Bool ?? true
            let content = UNMutableNotificationContent()
            content.title = beeps ? "Rest's almost over" : "Rest's over"
            content.body = beeps ? "Next set in 5 seconds." : "Time for your next set."
            // Five short beeps and a long one, ending right when rest does.
            content.sound = beeps ? UNNotificationSound(named: UNNotificationSoundName("countdown.wav")) : .default
            content.interruptionLevel = .timeSensitive
            let lead: TimeInterval = beeps ? 5 : 0
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, end.timeIntervalSinceNow - lead), repeats: false)
            center.add(UNNotificationRequest(identifier: self.notificationID, content: content, trigger: trigger))
        }
    }
}

/// Keeps rest notifications quiet while the app is open, since the app beeps on its own.
final class NotificationGate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationGate()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if notification.request.identifier == "rest-timer" {
            completionHandler([])
        } else {
            completionHandler([.banner, .list, .sound])
        }
    }
}
