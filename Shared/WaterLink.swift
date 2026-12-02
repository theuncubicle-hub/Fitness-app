import Foundation
import Observation
import WatchConnectivity
#if os(watchOS)
import WidgetKit
#endif

/// Water between iPhone and Apple Watch. The watch sends "+8 oz" (queued, so it arrives even if the phone is asleep);
/// the phone sends back today's total and goal.
@Observable
final class WaterLink: NSObject, WCSessionDelegate {
    static let shared = WaterLink()

    /// Watch side: today's total and goal in fluid ounces.
    private(set) var todayOz: Double = 0 { didSet { saveForComplication() } }
    private(set) var goalOz: Double = 64 { didSet { saveForComplication() } }
    private var day = Date()

    /// Phone side: called when the watch adds water.
    @ObservationIgnored var onAdd: ((Double, Date) -> Void)?

    func activate() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
        if let ctx = Optional(WCSession.default.receivedApplicationContext), !ctx.isEmpty { apply(ctx) }
    }

    /// Watch: add water.
    func add(_ oz: Double) {
        if !Calendar.current.isDateInToday(day) { todayOz = 0; day = Date() }
        todayOz += oz
        guard WCSession.default.activationState == .activated else { return }
        WCSession.default.transferUserInfo(["addWaterOz": oz, "at": Date().timeIntervalSince1970])
    }

    /// Phone: tell the watch today's numbers.
    func publish(todayOz: Double, goalOz: Double) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        #endif
        try? WCSession.default.updateApplicationContext(["waterOz": todayOz, "waterGoal": goalOz, "at": Date().timeIntervalSince1970])
    }

    private func apply(_ ctx: [String: Any]) {
        guard let oz = ctx["waterOz"] as? Double else { return }
        let at = Date(timeIntervalSince1970: ctx["at"] as? Double ?? 0)
        DispatchQueue.main.async {
            self.todayOz = Calendar.current.isDateInToday(at) ? oz : 0
            self.goalOz = ctx["waterGoal"] as? Double ?? 64
            self.day = Date()
        }
    }

    /// Watch: hand today's water to the watch-face complication.
    private func saveForComplication() {
        #if os(watchOS)
        guard let d = UserDefaults(suiteName: "group.com.theuncubicle.fitness") else { return }
        d.set(todayOz, forKey: "watchWaterOz")
        d.set(goalOz, forKey: "watchWaterGoal")
        d.set(Date().timeIntervalSince1970, forKey: "watchWaterDate")
        WidgetCenter.shared.reloadTimelines(ofKind: "BalanceWatchWater")
        #endif
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {}

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) { apply(applicationContext) }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        guard let oz = userInfo["addWaterOz"] as? Double else { return }
        let at = Date(timeIntervalSince1970: userInfo["at"] as? Double ?? Date().timeIntervalSince1970)
        DispatchQueue.main.async { self.onAdd?(oz, at) }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
