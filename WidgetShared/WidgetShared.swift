import AppIntents
import Foundation
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

// Code used by both the app and its widgets.

enum AppGroup {
    static let id = "group.com.theuncubicle.fitness"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
    static let pendingRouteKey = "pendingRoute"
    static let hideOnLockKey = "hideOnLockScreen"
}

/// Screens the widgets and controls can open.
enum AppRoute: String, CaseIterable {
    case today, logFood = "log-food", startWalk = "start-walk", workout

    var url: URL { URL(string: "balance://\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == "balance", let host = url.host() else { return nil }
        self.init(rawValue: host)
    }
}

/// The numbers the widgets show. The app writes this whenever something changes.
struct WidgetSnapshot: Codable, Equatable {
    var date: Date
    var budget: Int
    var eaten: Int
    var protein: Int
    var proteinTarget: Int
    var carbs: Int
    var carbsTarget: Int
    var fat: Int
    var fatTarget: Int
    var steps: Int
    var stepGoal: Int
    var streak: Int
    var nextWorkout: String?
    var nextFocus: String?
    var walksThisWeek: Int
    var walksTarget: Int
    var hideOnLockScreen: Bool

    var left: Int { budget - eaten }
    var isToday: Bool { Calendar.current.isDateInToday(date) }

    private static let key = "widgetSnapshot"

    static func load() -> WidgetSnapshot? {
        guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: Self.key) }
    }

    /// Yesterday's snapshot on a new day: food resets, goals carry over.
    func forToday() -> WidgetSnapshot {
        guard !isToday else { return self }
        var s = self
        s.date = Date()
        s.eaten = 0; s.protein = 0; s.carbs = 0; s.fat = 0; s.steps = 0
        return s
    }

    static let sample = WidgetSnapshot(date: Date(), budget: 1650, eaten: 1108, protein: 86, proteinTarget: 124, carbs: 102,
                                       carbsTarget: 165, fat: 38, fatTarget: 55, steps: 6210, stepGoal: 8000, streak: 4,
                                       nextWorkout: "Day B", nextFocus: "Full body", walksThisWeek: 2, walksTarget: 3,
                                       hideOnLockScreen: false)
}

/// Opens the app to a screen. Used by Control Center buttons and the Action button.
struct OpenBalanceIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Balance"
    static let openAppWhenRun = true

    @Parameter(title: "Screen") var screen: String

    init() { screen = AppRoute.today.rawValue }
    init(_ route: AppRoute) { screen = route.rawValue }

    func perform() async throws -> some IntentResult {
        AppGroup.defaults.set(screen, forKey: AppGroup.pendingRouteKey)
        return .result()
    }
}

/// Colors shared with the widgets (they can't use the app's color catalog).
enum BrandColor {
    static func dynamic(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color {
        Color(UIColor { trait in
            let c = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
    /// The main color she picked in the app (deep teal by default).
    static var accent: Color {
        let pair: (UInt32, UInt32)
        switch AppGroup.defaults.string(forKey: "accentChoice") ?? "teal" {
        case "ocean": pair = (0x2563EB, 0x5B8DF6)
        case "sage": pair = (0x3F7A57, 0x6FB08A)
        case "plum": pair = (0x7B4FA8, 0xA886D6)
        case "rose": pair = (0xC2416B, 0xE77A9C)
        case "slate": pair = (0x44566B, 0x8EA2B8)
        case "sunset": pair = (0xE8552F, 0xFF6B47)
        case "forest": pair = (0x40594B, 0x7FA38D)
        default: pair = (0x0E7C7B, 0x3FB5B2)
        }
        func rgb(_ h: UInt32) -> (Double, Double, Double) {
            (Double((h >> 16) & 0xFF) / 255, Double((h >> 8) & 0xFF) / 255, Double(h & 0xFF) / 255)
        }
        return dynamic(rgb(pair.0), rgb(pair.1))
    }
    static let protein = dynamic((0.25, 0.45, 0.94), (0.42, 0.58, 1.0))
    static let carbs = dynamic((0.91, 0.60, 0.07), (0.96, 0.70, 0.24))
    static let fat = dynamic((0.56, 0.39, 0.90), (0.66, 0.53, 0.96))
    static let positive = dynamic((0.12, 0.62, 0.42), (0.24, 0.77, 0.54))
    static let card = dynamic((1, 1, 1), (0.10, 0.10, 0.12))

    /// Live Activity background for a phase key.
    static func phase(_ key: String) -> Color {
        switch key {
        case "brisk", "move": return Color(red: 0.76, green: 0.25, blue: 0.12)
        case "easy": return Color(red: 0.06, green: 0.43, blue: 0.34)
        case "steady": return Color(red: 0.70, green: 0.40, blue: 0.05)
        case "warmup", "cooldown": return Color(red: 0.20, green: 0.27, blue: 0.45)
        case "mindful": return Color(red: 0.33, green: 0.25, blue: 0.55)
        case "active": return Color(red: 0.04, green: 0.38, blue: 0.40)
        case "rest": return Color(red: 0.06, green: 0.43, blue: 0.34)
        default: return Color(red: 0.12, green: 0.12, blue: 0.14)
        }
    }
}

#if canImport(ActivityKit)
/// Live Activity for a guided walk or a strength workout.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var phase: String
        var phaseKey: String
        var title: String
        var startedAt: Date
        /// When the current interval or rest ends (nil shows elapsed time instead).
        var endsAt: Date?
        var detail: String
        var steps: Int?
        var progress: Double
    }

    var name: String
    var kind: String
}
#endif

/// Lets the Lock Screen "Done set" button reach the app's workout code.
/// The app fills this in when it launches; the button runs inside the app.
enum WorkoutIntentBridge {
    @MainActor static var completeSet: (() -> Void)?
}

/// "Done set" on the Lock Screen and Dynamic Island: checks off the next set and starts rest.
struct CompleteSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Done set"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await MainActor.run { WorkoutIntentBridge.completeSet?() }
        return .result()
    }
}


/// Today's water for the widget. The app writes it; the widget's "+ Cup" adds to `pendingOz`, which the app imports.
enum WaterShare {
    static let todayKey = "waterTodayOz", goalKey = "waterGoalOz", dateKey = "waterDate", pendingKey = "waterPendingOz"

    static var today: Double {
        let d = AppGroup.defaults
        let date = Date(timeIntervalSince1970: d.double(forKey: dateKey))
        return Calendar.current.isDateInToday(date) ? d.double(forKey: todayKey) : 0
    }
    static var goal: Double { let g = AppGroup.defaults.double(forKey: goalKey); return g > 0 ? g : 64 }

    static func write(today: Double, goal: Double) {
        let d = AppGroup.defaults
        d.set(today, forKey: todayKey)
        d.set(goal, forKey: goalKey)
        d.set(Date().timeIntervalSince1970, forKey: dateKey)
    }

    /// Takes water added from the widget since the app last looked.
    static func takePending() -> Double {
        let d = AppGroup.defaults
        let v = d.double(forKey: pendingKey)
        d.set(0, forKey: pendingKey)
        return v
    }
}

/// "+ Cup" on the water widget: adds 8 oz without opening the app.
struct AddWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Add a cup of water"
    static let description = IntentDescription("Logs 8 oz of water in Balance.")

    @Parameter(title: "Ounces", default: 8) var ounces: Double

    init() {}
    init(ounces: Double) { self.ounces = ounces }

    func perform() async throws -> some IntentResult {
        let d = AppGroup.defaults
        d.set(d.double(forKey: WaterShare.pendingKey) + ounces, forKey: WaterShare.pendingKey)
        WaterShare.write(today: WaterShare.today + ounces, goal: WaterShare.goal)
        return .result()
    }
}
