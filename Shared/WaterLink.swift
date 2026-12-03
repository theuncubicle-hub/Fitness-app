import Foundation
import Observation
import WatchConnectivity
#if os(watchOS)
import WidgetKit
#endif

/// Water and plan workouts between iPhone and Apple Watch. The watch sends "+8 oz" and finished workouts
/// (queued, so they arrive even if the phone is asleep); the phone sends back today's water and the next planned workout.
@Observable
final class WaterLink: NSObject, WCSessionDelegate {
    static let shared = WaterLink()

    /// Watch side: today's total and goal in fluid ounces.
    private(set) var todayOz: Double = 0 { didSet { saveForComplication() } }
    private(set) var goalOz: Double = 64 { didSet { saveForComplication() } }
    private var day = Date()

    /// Phone side: called when the watch adds water.
    @ObservationIgnored var onAdd: ((Double, Date) -> Void)?
    /// Phone side: called when she finishes a workout on the watch alone.
    @ObservationIgnored var onWorkout: ((WatchFinishedWorkout) -> Void)? {
        didSet { if onWorkout != nil { flushPendingWorkouts() } }
    }
    @ObservationIgnored private var pendingWorkouts: [WatchFinishedWorkout] = []
    /// Watch side: the next planned workout from the phone.
    private(set) var nextWorkout: WatchPlanWorkout? = WaterLink.savedWorkout()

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
        var ctx = WCSession.default.applicationContext
        ctx["waterOz"] = todayOz
        ctx["waterGoal"] = goalOz
        ctx["at"] = Date().timeIntervalSince1970
        try? WCSession.default.updateApplicationContext(ctx)
    }

    /// Phone: copy the next planned workout to the watch.
    func publish(workout: WatchPlanWorkout?) {
        guard WCSession.isSupported(), WCSession.default.activationState == .activated else { return }
        #if os(iOS)
        guard WCSession.default.isPaired, WCSession.default.isWatchAppInstalled else { return }
        #endif
        var ctx = WCSession.default.applicationContext
        ctx["nextWorkout"] = workout.flatMap { try? JSONEncoder().encode($0) } ?? Data()
        try? WCSession.default.updateApplicationContext(ctx)
    }

    /// Watch: send a finished workout to the phone.
    func send(finished: WatchFinishedWorkout) {
        guard let data = try? JSONEncoder().encode(finished) else { return }
        WCSession.default.transferUserInfo(["finishedWorkout": data])
    }

    private static func savedWorkout() -> WatchPlanWorkout? {
        guard let data = UserDefaults.standard.data(forKey: "watchNextWorkout") else { return nil }
        return try? JSONDecoder().decode(WatchPlanWorkout.self, from: data)
    }

    private func flushPendingWorkouts() {
        guard let onWorkout else { return }
        let list = pendingWorkouts
        pendingWorkouts = []
        list.forEach(onWorkout)
    }

    private func apply(_ ctx: [String: Any]) {
        if let data = ctx["nextWorkout"] as? Data {
            let plan = data.isEmpty ? nil : try? JSONDecoder().decode(WatchPlanWorkout.self, from: data)
            UserDefaults.standard.set(data, forKey: "watchNextWorkout")
            DispatchQueue.main.async { self.nextWorkout = plan }
        }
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
        if let data = userInfo["finishedWorkout"] as? Data, let w = try? JSONDecoder().decode(WatchFinishedWorkout.self, from: data) {
            DispatchQueue.main.async {
                if let onWorkout = self.onWorkout { onWorkout(w) } else { self.pendingWorkouts.append(w) }
            }
            return
        }
        guard let oz = userInfo["addWaterOz"] as? Double else { return }
        let at = Date(timeIntervalSince1970: userInfo["at"] as? Double ?? Date().timeIntervalSince1970)
        DispatchQueue.main.async { self.onAdd?(oz, at) }
    }

    #if os(iOS)
    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
    #endif
}
