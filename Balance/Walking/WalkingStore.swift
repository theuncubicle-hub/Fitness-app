import CoreMotion
import Foundation
import SwiftData

struct WalkSession: Codable, Identifiable, Hashable {
    var id = UUID()
    var date = Date()
    var programID: String
    var name: String
    var minutes: Double
    var steps: Int
    var distanceM: Double
    var kcal: Double
}

/// Her walking plan, finished walks, badges and recent step counts. Stored on the phone.
struct WalkingData: Codable {
    var stepGoal: Int = 6000
    var walksPerWeek: Int = 3
    var planStart = Date()
    var lastGoalReview = Date()
    var sessions: [WalkSession] = []
    var badges: [String: Date] = [:]
    /// Day ("yyyy-MM-dd") → steps.
    var steps: [String: Int] = [:]
    var stepsUpdated: Date?
    var configured = false

    static let storeKey = "walking"
}

enum Badge: String, CaseIterable, Identifiable {
    case firstWalk, threeInWeek, streak3, streak7, streak14, streak30, steps10k, steps15k, week50k,
         walks10, walks25, walks50, intervals5, miles25, monthChallenge

    var id: String { rawValue }

    var title: String {
        switch self {
        case .firstWalk: return "First steps"
        case .threeInWeek: return "Hat trick"
        case .streak3: return "3-day streak"
        case .streak7: return "Week strong"
        case .streak14: return "Two weeks"
        case .streak30: return "Unstoppable"
        case .steps10k: return "10K day"
        case .steps15k: return "15K day"
        case .week50k: return "50K week"
        case .walks10: return "10 walks"
        case .walks25: return "25 walks"
        case .walks50: return "50 walks"
        case .intervals5: return "Interval pro"
        case .miles25: return "25 miles"
        case .monthChallenge: return "Monthly champ"
        }
    }

    var detail: String {
        switch self {
        case .firstWalk: return "Finish your first guided walk"
        case .threeInWeek: return "3 guided walks in one week"
        case .streak3: return "Hit your step goal 3 days in a row"
        case .streak7: return "Hit your step goal 7 days in a row"
        case .streak14: return "Hit your step goal 14 days in a row"
        case .streak30: return "Hit your step goal 30 days in a row"
        case .steps10k: return "Walk 10,000 steps in a day"
        case .steps15k: return "Walk 15,000 steps in a day"
        case .week50k: return "50,000 steps in one week"
        case .walks10: return "Finish 10 guided walks"
        case .walks25: return "Finish 25 guided walks"
        case .walks50: return "Finish 50 guided walks"
        case .intervals5: return "Finish 5 interval walks"
        case .miles25: return "Walk 25 miles in guided walks"
        case .monthChallenge: return "Complete a monthly challenge"
        }
    }

    var symbol: String {
        switch self {
        case .firstWalk: return "shoeprints.fill"
        case .threeInWeek: return "3.circle.fill"
        case .streak3, .streak7, .streak14, .streak30: return "flame.fill"
        case .steps10k, .steps15k, .week50k: return "figure.walk"
        case .walks10, .walks25, .walks50: return "star.fill"
        case .intervals5: return "waveform.path.ecg"
        case .miles25: return "map.fill"
        case .monthChallenge: return "trophy.fill"
        }
    }
}

enum Walking {
    static let dayFormat: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func key(_ date: Date) -> String { dayFormat.string(from: date) }

    static func load(_ context: ModelContext) -> WalkingData {
        DocStore.load(WalkingData.self, key: WalkingData.storeKey, in: context) ?? WalkingData()
    }

    static func save(_ data: WalkingData, _ context: ModelContext) {
        DocStore.save(data, key: WalkingData.storeKey, in: context)
        try? context.save()
    }

    // MARK: Steps

    /// Daily steps for the last `days` days: Apple Health when connected, otherwise the phone's motion chip (7 days).
    static func fetchSteps(days: Int = 60) async -> [String: Int] {
        let health = HealthManager.shared
        if health.isEnabled && health.isAvailable {
            let byDay = await health.dailySteps(days: days)
            if !byDay.isEmpty { return byDay }
        }
        guard CMPedometer.isStepCountingAvailable() else { return [:] }
        let pedometer = CMPedometer()
        var out: [String: Int] = [:]
        for offset in 0..<7 {
            let start = Date().startOfDay.adding(days: -offset)
            let end = offset == 0 ? Date() : start.adding(days: 1)
            let steps: Int = await withCheckedContinuation { cont in
                pedometer.queryPedometerData(from: start, to: end) { data, _ in
                    cont.resume(returning: data?.numberOfSteps.intValue ?? 0)
                }
            }
            out[key(start)] = steps
        }
        return out
    }

    @MainActor
    static func refreshSteps(_ context: ModelContext) async {
        let steps = await fetchSteps()
        guard !steps.isEmpty else { return }
        var data = load(context)
        data.steps.merge(steps) { _, new in new }
        // Keep about three months.
        let cutoff = key(Date().adding(days: -90))
        data.steps = data.steps.filter { $0.key >= cutoff }
        data.stepsUpdated = Date()
        reviewGoal(&data)
        awardBadges(&data)
        save(data, context)
    }

    static func steps(on day: Date, _ data: WalkingData) -> Int { data.steps[key(day)] ?? 0 }

    /// Days in a row she hit her step goal (today counts once it's reached).
    static func streak(_ data: WalkingData) -> Int {
        var count = 0
        var day = Date().startOfDay
        if steps(on: day, data) < data.stepGoal { day = day.adding(days: -1) }
        while steps(on: day, data) >= data.stepGoal && count < 400 {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }

    static func walksThisWeek(_ data: WalkingData) -> Int {
        let start = Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return data.sessions.filter { $0.date >= start }.count
    }

    // MARK: Plan

    /// Sets her starting step goal and walks per week from her level and recent steps.
    static func setUpPlan(_ data: inout WalkingData, assessment: Assessment?) {
        let level = assessment?.level ?? .completeBeginner
        let recent = (1...14).map { steps(on: Date().adding(days: -$0), data) }.filter { $0 > 0 }
        let fallback = [ExperienceLevel.completeBeginner: 5000, .novice: 6500, .intermediate: 8000, .advanced: 10000][level] ?? 6000
        var goal = fallback
        if recent.count >= 5 {
            let avg = recent.reduce(0, +) / recent.count
            goal = Int((Double(avg) * 1.1 + 500) / 500) * 500
        }
        data.stepGoal = min(12000, max(3000, goal))
        data.walksPerWeek = [ExperienceLevel.completeBeginner: 3, .novice: 3, .intermediate: 4, .advanced: 5][level] ?? 3
        data.planStart = Date()
        data.lastGoalReview = Date()
    }

    /// Each week, raise the goal a little if she hit it on most days.
    static func reviewGoal(_ data: inout WalkingData) {
        guard Date().timeIntervalSince(data.lastGoalReview) >= 7 * 86400 else { return }
        let hits = (1...7).filter { steps(on: Date().adding(days: -$0), data) >= data.stepGoal }.count
        if hits >= 5 { data.stepGoal = min(15000, data.stepGoal + 500) }
        else if hits <= 1 { data.stepGoal = max(3000, data.stepGoal - 500) }
        data.lastGoalReview = Date()
    }

    /// Which guided walk to suggest next.
    static func suggested(_ data: WalkingData, assessment: Assessment?, gear: CardioGear = CardioGear()) -> String {
        if let a = assessment, a.balance == .hard || a.avoid.contains(.balanceWork) { return "chair" }
        let done = data.sessions.suffix(3).map(\.programID)
        var rotation = assessment?.place == .gym ? ["interval", "treadmill", "brisk", "mindful"] : ["interval", "brisk", "indoor", "mindful"]
        // Her own machines first: they're the easiest to use on any day.
        if gear.has(.walkingPad) { rotation.insert("walkingpad", at: 1) }
        if gear.has(.treadmill) && !rotation.contains("treadmill") { rotation.insert("treadmill", at: 1) }
        for (kind, id) in [(EquipmentKind.exerciseBike, "bike"), (.rower, "rower"), (.elliptical, "elliptical")] where gear.has(kind) {
            rotation.insert(id, at: min(3, rotation.count))
        }
        return rotation.first { !done.contains($0) } ?? "interval"
    }

    // MARK: Challenges and badges

    struct Challenge: Identifiable {
        var id: String { title }
        let title: String
        let detail: String
        let progress: Int
        let target: Int
        var done: Bool { progress >= target }
    }

    static func monthlyChallenges(_ data: WalkingData) -> [Challenge] {
        let cal = Calendar.current
        let monthStart = cal.dateInterval(of: .month, for: Date())?.start ?? Date()
        let monthName = Date().formatted(.dateTime.month(.wide))
        let walks = data.sessions.filter { $0.date >= monthStart }.count
        var goalDays = 0
        var day = monthStart
        while day <= Date() {
            if steps(on: day, data) >= data.stepGoal { goalDays += 1 }
            day = day.adding(days: 1)
        }
        let monthSteps = data.steps.filter { $0.key >= key(monthStart) }.values.reduce(0, +)
        return [
            Challenge(title: "\(monthName) walks", detail: "Finish 12 guided walks this month", progress: walks, target: 12),
            Challenge(title: "Goal getter", detail: "Hit your step goal on 20 days", progress: goalDays, target: 20),
            Challenge(title: "200K steps", detail: "Walk 200,000 steps this month", progress: monthSteps, target: 200_000),
        ]
    }

    /// Adds any badges she's earned. Returns the new ones.
    @discardableResult
    static func awardBadges(_ data: inout WalkingData) -> [Badge] {
        var earned: [Badge] = []
        func award(_ b: Badge, _ condition: Bool) {
            if condition && data.badges[b.rawValue] == nil {
                data.badges[b.rawValue] = Date()
                earned.append(b)
            }
        }
        let walks = data.sessions.count
        let s = streak(data)
        let maxDay = data.steps.values.max() ?? 0
        let week = (0..<7).map { steps(on: Date().adding(days: -$0), data) }.reduce(0, +)
        let miles = data.sessions.reduce(0) { $0 + $1.distanceM } / 1609.34
        award(.firstWalk, walks >= 1)
        award(.threeInWeek, walksThisWeek(data) >= 3)
        award(.streak3, s >= 3)
        award(.streak7, s >= 7)
        award(.streak14, s >= 14)
        award(.streak30, s >= 30)
        award(.steps10k, maxDay >= 10_000)
        award(.steps15k, maxDay >= 15_000)
        award(.week50k, week >= 50_000)
        award(.walks10, walks >= 10)
        award(.walks25, walks >= 25)
        award(.walks50, walks >= 50)
        award(.intervals5, data.sessions.filter { $0.programID == "interval" }.count >= 5)
        award(.miles25, miles >= 25)
        award(.monthChallenge, monthlyChallenges(data).contains { $0.done })
        return earned
    }
}
