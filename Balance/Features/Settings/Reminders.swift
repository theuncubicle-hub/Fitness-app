import SwiftData
import SwiftUI
import UserNotifications
import WidgetKit
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Smart reminders through the day: workout due, meals, water, a note from the coach and a nudge when she's been away.
/// Nothing is sent once she's already done it, never during quiet hours, and at most four a day.
/// Messages are written on the iPhone; nothing leaves the phone.
@MainActor
enum Reminders {
    enum Kind: String, CaseIterable, Identifiable {
        case workout, meals, water, motivation, away
        var id: String { rawValue }
        var key: String { "reminder_\(rawValue)" }
        var title: String {
            switch self {
            case .workout: return "Workout due"
            case .meals: return "Log meals"
            case .water: return "Water"
            case .motivation: return "Coach motivation"
            case .away: return "Haven't seen you"
            }
        }
        var detail: String {
            switch self {
            case .workout: return "On days you haven't trained yet, at your usual time"
            case .meals: return "If a meal isn't logged by its usual time"
            case .water: return "Spaced through the day until you hit your goal"
            case .motivation: return "A short note from your coach, written from your progress, once a day"
            case .away: return "If you haven't opened Balance in 2 days"
            }
        }
        /// Lower is more important when a day has too many.
        var priority: Int {
            switch self {
            case .away: return 0
            case .workout: return 1
            case .motivation: return 2
            case .meals: return 3
            case .water: return 4
            }
        }
    }

    static let maxPerDay = 4
    private static let prefix = "bal-"
    private static var container: ModelContainer?
    private static var pending: Task<Void, Never>?

    static func setUp(_ container: ModelContainer) { self.container = container }

    static func isOn(_ k: Kind) -> Bool {
        let d = UserDefaults.standard
        return d.object(forKey: k.key) == nil ? true : d.bool(forKey: k.key)
    }

    static var quietStart: Int {
        get { UserDefaults.standard.object(forKey: "quietStart") as? Int ?? 21 }
        set { UserDefaults.standard.set(newValue, forKey: "quietStart") }
    }
    static var quietEnd: Int {
        get { UserDefaults.standard.object(forKey: "quietEnd") as? Int ?? 7 }
        set { UserDefaults.standard.set(newValue, forKey: "quietEnd") }
    }

    /// Asks for permission once, after setup.
    static func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        scheduleSoon()
    }

    /// Re-plans reminders shortly (several logs in a row only re-plan once).
    static func scheduleSoon() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            await schedule()
        }
    }

    private struct Planned {
        let id: String
        let kind: Kind
        let date: Date
        let title: String
        let body: String
    }

    static func schedule() async {
        guard let container else { return }
        let center = UNUserNotificationCenter.current()
        let ours = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(prefix) }
        center.removePendingNotificationRequests(withIdentifiers: ours)
        let auth = await center.notificationSettings().authorizationStatus
        guard auth == .authorized || auth == .provisional else { return }

        let context = container.mainContext
        guard let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first, profile.onboarded else { return }
        let coach = CoachSettings.shared.persona
        let name = CoachSettings.shared.callMe.isEmpty ? profile.name : CoachSettings.shared.callMe
        let cal = Calendar.current
        let now = Date()
        var plans: [Planned] = []

        // Data about today.
        let today = now.startOfDay
        let tomorrow = today.adding(days: 1)
        let food = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= today && $0.day < tomorrow }))) ?? []
        let water = (try? context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= today }))) ?? []
        let doneWorkouts = (try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.endedAt != nil },
                                                                         sortBy: [SortDescriptor(\.startedAt, order: .reverse)]))) ?? []
        let trainedToday = doneWorkouts.first.map { cal.isDateInToday($0.startedAt) } ?? false
        let weightKg = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])).first?.kg) ?? profile.startWeightKg
        let waterGoal = WaterGoal.oz(weightKg: weightKg)
        let waterToday = water.reduce(0) { $0 + $1.oz }
        let plan = Coach.plan(in: context)

        func at(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date {
            cal.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }

        // Workout: her usual time, today if she hasn't trained, and tomorrow.
        if isOn(.workout), let day = plan?.nextDay {
            let recent = doneWorkouts.prefix(8).map { cal.component(.hour, from: $0.startedAt) }
            let hour = recent.isEmpty ? 17 : recent.reduce(0, +) / recent.count
            let text = await write(coach: coach, name: name, goal: "remind them their workout is up",
                                   facts: "Next workout: \(day.name), \(day.focus), \(day.items.count) exercises. Workouts finished in total: \(doneWorkouts.count).",
                                   fallback: "\(day.name) (\(day.focus.lowercased())) is up. About \(day.items.count * 4 + 8) minutes. Let's get it done.") ?? ""
            if !trainedToday { plans.append(Planned(id: "\(prefix)workout-0", kind: .workout, date: at(today, hour, 30), title: "Time to train", body: text)) }
            plans.append(Planned(id: "\(prefix)workout-1", kind: .workout, date: at(tomorrow, hour, 30), title: "Time to train", body: text))
        }

        // Meals: only ones not logged yet.
        if isOn(.meals) {
            let times: [(Meal, Int, Int)] = [(.breakfast, 9, 45), (.lunch, 13, 30), (.dinner, 19, 30)]
            for (offset, day) in [today, tomorrow].enumerated() {
                for (meal, h, m) in times where offset == 1 || !food.contains(where: { $0.meal == meal }) {
                    plans.append(Planned(id: "\(prefix)meal-\(offset)-\(meal.rawValue)", kind: .meals, date: at(day, h, m),
                                         title: "Log \(meal.label.lowercased())?",
                                         body: "A quick entry keeps your numbers right. Tap to log \(meal.label.lowercased())."))
                }
            }
        }

        // Water: every two hours, skipped once she's on pace for her goal.
        if isOn(.water) {
            let cups = Int((waterGoal / 8).rounded())
            for (offset, day) in [today, tomorrow].enumerated() {
                for h in stride(from: 10, through: 18, by: 2) {
                    let expected = waterGoal * Double(h - 8) / 12
                    if offset == 0 && waterToday >= expected { continue }
                    if offset == 0 && waterToday >= waterGoal { break }
                    let had = offset == 0 ? Int(waterToday / 8) : 0
                    plans.append(Planned(id: "\(prefix)water-\(offset)-\(h)", kind: .water, date: at(day, h, 5), title: "Water check",
                                         body: offset == 0 ? "You're at \(had) of \(cups) cups. One glass now keeps you on track." : "Aim for about \(Int(expected / 8)) cups by now. Grab a glass."))
                }
            }
        }

        // Coach motivation: written from her real progress, cached per day.
        if isOn(.motivation) {
            for (offset, day) in [today, tomorrow].enumerated() {
                let key = "motivation-\(day.formatted(.iso8601.year().month().day()))"
                var text = UserDefaults.standard.string(forKey: key)
                if text == nil {
                    let streak = WaterGoal.streak(water, goal: waterGoal)
                    let facts = [
                        "Workouts finished: \(doneWorkouts.count).",
                        doneWorkouts.first.map { "Last workout: \($0.name), \($0.startedAt.formatted(.relative(presentation: .named)))." } ?? "",
                        "Goal: \(profile.assessment?.goal.label ?? "feel healthier").",
                        streak > 1 ? "Water goal streak: \(streak) days." : "",
                        CoachMemoryText.recent(context),
                    ].filter { !$0.isEmpty }.joined(separator: " ")
                    text = await write(coach: coach, name: name, goal: "send a short, specific motivational note for the day (not a generic quote)", facts: facts, fallback: nil)
                    if let text { UserDefaults.standard.set(text, forKey: key) }
                }
                if let text { plans.append(Planned(id: "\(prefix)motivation-\(offset)", kind: .motivation, date: at(day, 8, 20), title: coach.name, body: text)) }
            }
        }

        // Away: two days from now, replaced every time she opens the app.
        if isOn(.away) {
            plans.append(Planned(id: "\(prefix)away", kind: .away, date: now.addingTimeInterval(2 * 86_400), title: coach.name,
                                 body: name.isEmpty ? "Haven't seen you in a couple of days. Five minutes today still counts." : "\(name), haven't seen you in a couple of days. Five minutes today still counts."))
        }

        // Future only, outside quiet hours, at most four per day by importance.
        let usable = plans.filter { $0.date > now.addingTimeInterval(60) && !isQuiet($0.date) }
        let byDay = Dictionary(grouping: usable) { cal.startOfDay(for: $0.date) }
        for (_, items) in byDay {
            for p in items.sorted(by: { $0.kind.priority < $1.kind.priority || ($0.kind.priority == $1.kind.priority && $0.date < $1.date) }).prefix(maxPerDay) {
                let content = UNMutableNotificationContent()
                content.title = p.title
                content.body = p.body
                content.sound = .default
                content.threadIdentifier = p.kind.rawValue
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: p.date)
                try? await center.add(UNNotificationRequest(identifier: p.id, content: content,
                                                            trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)))
            }
        }
    }

    private static func isQuiet(_ date: Date) -> Bool {
        let h = Calendar.current.component(.hour, from: date)
        return quietStart > quietEnd ? (h >= quietStart || h < quietEnd) : (h >= quietStart && h < quietEnd)
    }

    /// One or two sentences in the coach's voice from her data. Nil (or the fallback) when the on-device model isn't available.
    private static func write(coach: CoachPersona, name: String, goal: String, facts: String, fallback: String?) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            let session = LanguageModelSession(instructions: """
            \(coach.voiceStyle)
            Write a phone notification, one or two sentences, under 25 words. Goal: \(goal).
            Use only the facts given and make it specific to them. Don't invent numbers. No greeting, no introduction, no emojis, no hashtags, no quotes from famous people.
            \(name.isEmpty ? "Don't use a name." : "You may use their name, \(name), once.")
            """)
            if let t = try? await session.respond(to: facts).content.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\""))),
               t.count > 10, t.count < 200 {
                return t
            }
        }
        #endif
        return fallback
    }
}

/// A few remembered facts, so coach notes can be personal.
enum CoachMemoryText {
    @MainActor
    static func recent(_ context: ModelContext) -> String {
        var d = FetchDescriptor<CoachMemory>(sortBy: [SortDescriptor(\.createdAt, order: .reverse)])
        d.fetchLimit = 3
        let facts = ((try? context.fetch(d)) ?? []).map(\.text)
        return facts.isEmpty ? "" : "Things they've shared: " + facts.joined(separator: "; ") + "."
    }
}

/// Re-plans water (and the rest) after she logs water, and updates the widget and Watch.
enum WaterReminders {
    @MainActor static func refresh() {
        Reminders.scheduleSoon()
        WaterSync.publish()
    }
}

/// Keeps the water widget and the Watch in step with the app.
@MainActor
enum WaterSync {
    private static var container: ModelContainer?

    static func setUp(_ container: ModelContainer) {
        self.container = container
        WaterLink.shared.onAdd = { oz, at in
            add(oz, at: at)
        }
        WaterLink.shared.activate()
    }

    /// Brings in water added from the widget.
    static func importPending() {
        let oz = WaterShare.takePending()
        if oz > 0 { add(oz, at: Date()) } else { publish() }
    }

    static func add(_ oz: Double, at date: Date) {
        guard let context = container?.mainContext else { return }
        context.insert(WaterEntry(oz: oz, date: date))
        try? context.save()
        Reminders.scheduleSoon()
        publish()
    }

    static func publish() {
        guard let context = container?.mainContext else { return }
        let start = Date().startOfDay
        let total = ((try? context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= start }))) ?? []).reduce(0) { $0 + $1.oz }
        let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first
        let weight = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])).first?.kg) ?? profile?.startWeightKg
        let goal = WaterGoal.oz(weightKg: weight)
        WaterShare.write(today: total, goal: goal)
        WidgetCenter.shared.reloadTimelines(ofKind: "BalanceWater")
        WaterLink.shared.publish(todayOz: total, goalOz: goal)
    }
}

/// Settings › Reminders.
struct ReminderSettingsView: View {
    @State private var toggles: [Reminders.Kind: Bool] = [:]
    @State private var weighIn = WeighInSchedule.load()
    @State private var quietStart = Reminders.quietStart
    @State private var quietEnd = Reminders.quietEnd
    @State private var denied = false
    @AppStorage(CoachGreeting.enabledKey) private var greet = true

    var body: some View {
        Form {
            if denied {
                Section {
                    Label("Notifications are off for Balance. Turn them on in Settings › Notifications › Balance.", systemImage: "bell.slash")
                        .font(.footnote)
                    Button("Open Settings") { if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) } }
                }
            }
            Section {
                row(.workout)
                Toggle(isOn: Binding(get: { weighIn.reminderOn }, set: { weighIn.reminderOn = $0; weighIn.save() })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Weigh-in")
                        Text("On your weigh-in days (\(weighIn.summary.lowercased()))").font(.caption).foregroundStyle(.secondary)
                    }
                }
                row(.meals)
                row(.water)
                row(.motivation)
                row(.away)
            } footer: {
                Text("At most \(Reminders.maxPerDay) a day. Nothing is sent once you've already done it. Messages are written on your iPhone; nothing leaves your phone.")
            }
            Section("Quiet hours") {
                Picker("Starts", selection: $quietStart) { ForEach(18..<24, id: \.self) { Text(hourLabel($0)).tag($0) } }
                Picker("Ends", selection: $quietEnd) { ForEach(4..<11, id: \.self) { Text(hourLabel($0)).tag($0) } }
            }
            Section {
                Toggle("Greeting when I open the app", isOn: $greet)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { for k in Reminders.Kind.allCases { toggles[k] = Reminders.isOn(k) } }
        .task {
            await Reminders.requestPermissionIfNeeded()
            denied = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied
        }
        .onChange(of: quietStart) { _, v in Reminders.quietStart = v; Reminders.scheduleSoon() }
        .onChange(of: quietEnd) { _, v in Reminders.quietEnd = v; Reminders.scheduleSoon() }
    }

    private func row(_ k: Reminders.Kind) -> some View {
        Toggle(isOn: Binding(get: { toggles[k] ?? true }, set: { v in
            toggles[k] = v
            UserDefaults.standard.set(v, forKey: k.key)
            Reminders.scheduleSoon()
        })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(k.title)
                Text(k.detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func hourLabel(_ h: Int) -> String {
        let d = Calendar.current.date(bySettingHour: h, minute: 0, second: 0, of: Date()) ?? Date()
        return d.formatted(date: .omitted, time: .shortened)
    }
}
