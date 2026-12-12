import SwiftData
import SwiftUI

/// The More tab: profile, plan settings, app settings and help, in one menu.
struct SettingsView: View {
    @Bindable var profile: UserProfile
    var inSheet = false
    @Environment(\.dismiss) private var dismissSheet
    @Environment(\.modelContext) private var context
    @State private var showCoachStyle = false
    @State private var showCoachPicker = false
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var editGoals = false
    @State private var showAssessment = false
    @AppStorage("todayDetailed") private var detailed = true
    @AppStorage(Beeper.enabledKey) private var countdownBeeps = true
    private let appearance = AppAppearance.shared
    private let theme = ThemeSettings.shared

    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { editGoals = true } label: {
                        HStack(spacing: 14) {
                            Text(String(profile.name.prefix(1)).uppercased().ifEmpty("B"))
                                .font(.title3.weight(.bold)).foregroundStyle(.white)
                                .frame(width: 48, height: 48)
                                .background(Color.brand, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(profile.name.isEmpty ? "Your profile" : profile.name).font(.headline).foregroundStyle(.primary)
                                Text(profileLine).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                }

                Section("Your coach") {
                    let p = CoachSettings.shared.persona
                    Button { showCoachPicker = true } label: {
                        HStack(spacing: 12) {
                            Image(p.headshot).resizable().scaledToFill().frame(width: 34, height: 34).clipShape(Circle())
                                .background(p.tint, in: Circle())
                            Text("Coach").foregroundStyle(.primary)
                            Spacer()
                            Text(p.name).foregroundStyle(.secondary)
                        }
                    }
                    Button { showCoachStyle = true } label: {
                        menuLabel("Coach style and memory", value: "", symbol: "slider.horizontal.3")
                    }
                }

                Section("My plan") {
                    row("Goals and calories", value: "\(targets.calories) cal", symbol: "target") { editGoals = true }
                    Button { showAssessment = true } label: {
                        menuLabel(profile.assessment == nil ? "Take the fitness assessment" : "Fitness assessment",
                                  value: profile.assessment?.level.label ?? "", symbol: "list.clipboard")
                    }
                    NavigationLink { NutritionSettingsView(profile: profile) } label: {
                        menuLabel("Macros", value: "\(targets.proteinG) g protein", symbol: "chart.pie")
                    }
                    Picker(selection: Binding(
                        get: { profile.assessment?.usesTargetedSplit ?? true },
                        set: { targeted in
                            guard var a = profile.assessment else { return }
                            a.splitStyle = targeted ? "targeted" : "whole"
                            profile.assessment = a
                            Coach.rebuildPlan(profile: profile, context: context)
                        })) {
                        Text("Targeted days").tag(true)
                        Text("Whole body each day").tag(false)
                    } label: {
                        menuLabel("Workout split", value: "", symbol: "square.split.2x2")
                    }
                    NavigationLink { WeighInSettingsView() } label: {
                        menuLabel("Weigh-ins", value: WeighInSchedule.load().summary, symbol: "scalemass")
                    }
                    NavigationLink { EquipmentListView(profile: profile) } label: {
                        menuLabel("Equipment and places", value: "", symbol: "dumbbell")
                    }
                    NavigationLink { CardioGearView(metric: profile.usesMetric) } label: {
                        menuLabel("Cardio machines at home", value: "", symbol: "figure.walk.treadmill")
                    }
                }

                Section("App") {
                    NavigationLink { ReminderSettingsView() } label: {
                        menuLabel("Reminders", value: "", symbol: "bell.badge")
                    }
                    NavigationLink { BarcodeSettingsView() } label: {
                        menuLabel("Barcodes", value: "", symbol: "barcode.viewfinder")
                    }
                    NavigationLink { ThemeSettingsView() } label: {
                        menuLabel("Theme and colors", value: theme.mode == .automatic ? "Seasonal" : appearance.accent.label, symbol: "paintpalette")
                    }
                    Picker(selection: $detailed) {
                        Text("Detailed").tag(true)
                        Text("Simple").tag(false)
                    } label: {
                        menuLabel("Today screen", value: "", symbol: "rectangle.grid.1x2")
                    }
                    NavigationLink { HealthSettingsView(profile: profile) } label: {
                        menuLabel("Apple Health and Watch", value: profile.healthEnabled ? "On" : "Off", symbol: "heart")
                    }
                    NavigationLink { WidgetSettingsView() } label: {
                        menuLabel("Widgets", value: "", symbol: "square.grid.2x2")
                    }
                    Toggle(isOn: $countdownBeeps) {
                        menuLabel("Countdown beeps", value: "", symbol: "speaker.wave.2")
                    }
                    Picker(selection: $profile.usesMetric) {
                        Text("Pounds").tag(false)
                        Text("Kilograms").tag(true)
                    } label: {
                        menuLabel("Units", value: "", symbol: "ruler")
                    }
                }

                Section("Help") {
                    NavigationLink { HelpView() } label: { menuLabel("How Balance works", value: "", symbol: "questionmark.circle") }
                    NavigationLink { DataPrivacyView() } label: { menuLabel("Your data and privacy", value: "", symbol: "lock.shield") }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Profile and settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if inSheet { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismissSheet() }.fontWeight(.semibold) } }
            }
            .fullScreenCover(isPresented: $showAssessment) { AssessmentFlow(profile: profile) }
            .sheet(isPresented: $showCoachStyle) { CoachStyleView(profile: profile) }
            .sheet(isPresented: $showCoachPicker) { CoachPickerView(profile: profile) }
            .sheet(isPresented: $editGoals) {
                NavigationStack { GoalsEditor(profile: profile) }
            }
        }
    }

    private var profileLine: String {
        var parts: [String] = []
        if let a = profile.assessment { parts.append(a.goal.label) }
        if let w = weights.first { parts.append(Units.weight(w.kg, metric: profile.usesMetric)) }
        parts.append(goalSummary)
        return parts.joined(separator: " · ")
    }

    private func row(_ title: String, value: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { menuLabel(title, value: value, symbol: symbol) }
    }

    private func menuLabel(_ title: String, value: String, symbol: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 30, height: 30)
                .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title).foregroundStyle(.primary)
            Spacer(minLength: 8)
            if !value.isEmpty { Text(value).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
        }
    }

    private var goalSummary: String {
        let change = profile.weeklyChangeKg
        let pace = Units.weight(abs(change), metric: profile.usesMetric)
        return change < -0.01 ? "Lose \(pace)/week" : change > 0.01 ? "Gain \(pace)/week" : "Maintain weight"
    }
}

extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

struct NutritionSettingsView: View {
    @Bindable var profile: UserProfile
    @AppStorage(NoNumbers.key) private var noNumbers = false
    @AppStorage(GroceryPrices.showKey) private var pricesOn = true
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }

    var body: some View {
        Form {
            Section {
                Picker("Macro split", selection: Binding(get: { MacroPreset.matching(profile) }, set: { $0.apply(to: profile) })) {
                    ForEach(MacroPreset.allCases) { Text($0.label).tag($0) }
                }
                LabeledContent("Calories", value: "\(targets.calories)")
                LabeledContent("Protein", value: "\(targets.proteinG) g")
                LabeledContent("Carbs", value: "\(targets.carbsG) g")
                LabeledContent("Fat", value: "\(targets.fatG) g")
            }
            Section {
                Toggle("Show grocery prices", isOn: $pricesOn)
            } footer: {
                Text("Meal plans show typical US grocery prices as estimates. Tap any price on your grocery list to set your own.")
            }
            Section {
                Toggle("No-numbers mode", isOn: $noNumbers)
            } footer: {
                Text("Hides calories and grams everywhere, including what your coach says. Today shows hand portions instead: a palm of protein, a fist of veggies, a cupped hand of carbs, a thumb of fats.")
            }
            Section {
                Toggle("Add exercise calories to budget", isOn: $profile.addExerciseCalories)
            } footer: {
                Text("When on, calories you burn from workouts and walks are added to what you can eat that day.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Macros")
    }
}

struct HealthSettingsView: View {
    @Bindable var profile: UserProfile

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(get: { profile.healthEnabled }, set: { setHealth($0) })) {
                    Label("Apple Health", systemImage: "heart.fill")
                }
                .disabled(!HealthManager.shared.isAvailable)
            } footer: {
                Text("Saves food, weight and workouts to Health, and reads steps, active calories and weight from your scale or watch. When it's on, workouts and walks can start the matching workout on your Apple Watch when you tap Start. You can fine-tune this in the Health app under Sharing › Apps › Balance.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Apple Health and Watch")
    }

    private func setHealth(_ on: Bool) {
        if on {
            Task {
                let ok = await HealthManager.shared.requestAuthorization()
                profile.healthEnabled = ok
                HealthManager.shared.isEnabled = ok
            }
        } else {
            profile.healthEnabled = false
            HealthManager.shared.isEnabled = false
        }
    }
}

struct WidgetSettingsView: View {
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            Section {
                Toggle("Hide numbers on Lock Screen", isOn: Binding(
                    get: { AppGroup.defaults.bool(forKey: AppGroup.hideOnLockKey) },
                    set: { AppGroup.defaults.set($0, forKey: AppGroup.hideOnLockKey); WidgetSync.update(context) }))
            } footer: {
                Text("Add Balance widgets from your Home Screen or Lock Screen: touch and hold, tap Edit, then Add Widget. Control Center buttons are under Add a Control.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Widgets")
    }
}

struct HelpView: View {
    private let topics: [(String, String, String)] = [
        ("circle.dashed.inset.filled", "Today", "Your calories left, protein, carbs and fat, and every meal. Tap protein, carbs or fat to see which foods added up. The + button logs food, a weigh-in or starts a workout."),
        ("fork.knife", "Food", "Search anything: grocery items, restaurants and coffee shops. Scan a barcode or a nutrition label, build a coffee drink, or describe a meal for an estimate."),
        ("figure.run", "Move", "Your plan's workouts for the week, plus walks, runs, rides, yoga and sports. Nothing starts until you press Start. Workouts can record on your Apple Watch."),
        ("chart.line.uptrend.xyaxis", "Progress", "Weight trend, workouts and how you're doing against your goals."),
        ("sparkles", "Ask Coach", "Questions about food, workouts or your plan. The coach runs on your iPhone."),
        ("line.3.horizontal", "More", "Goals, weigh-in days, equipment, theme and colors, Apple Health and your data."),
    ]

    var body: some View {
        List {
            ForEach(topics, id: \.1) { t in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: t.0).font(.title3).foregroundStyle(Color.brand).frame(width: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.1).font(.headline)
                        Text(t.2).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("How Balance works")
    }
}

struct DataPrivacyView: View {
    @Environment(\.modelContext) private var context
    @State private var confirmErase = false
    @State private var exportURL: URL?

    var body: some View {
        Form {
            Section {
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share export file", systemImage: "square.and.arrow.up") }
                } else {
                    Button { exportURL = DataExport.make(context: context) } label: {
                        Label("Export my data", systemImage: "arrow.down.doc")
                    }
                }
                Button(role: .destructive) { confirmErase = true } label: {
                    Label("Erase all data", systemImage: "trash")
                }
            } footer: {
                Text("Everything you log, including your assessment and health answers, stays on this iPhone. Balance has no account and no servers. The coach's AI runs on your iPhone. The only thing that ever goes online is a scanned barcode number, to look up the food.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Your data and privacy")
        .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) {
            Button("Erase all data", role: .destructive, action: eraseAll)
        } message: {
            Text("This deletes all food, workouts, routines, plans, equipment and weigh-ins from this iPhone. It can't be undone. Data already saved in Apple Health stays there.")
        }
    }

    private func eraseAll() {
        RestTimer.shared.stop()
        try? context.delete(model: FoodEntry.self)
        try? context.delete(model: FoodItem.self)
        try? context.delete(model: WeightEntry.self)
        try? context.delete(model: WorkoutSet.self)
        try? context.delete(model: WorkoutExercise.self)
        try? context.delete(model: Workout.self)
        try? context.delete(model: RoutineExercise.self)
        try? context.delete(model: Routine.self)
        try? context.delete(model: CustomExercise.self)
        try? context.delete(model: EquipmentProfile.self)
        try? context.delete(model: StoredDoc.self)
        try? context.delete(model: UserProfile.self)
        UserDefaults.standard.removeObject(forKey: "assessmentPrompted")
        try? context.save()
    }
}

enum MacroPreset: String, CaseIterable, Identifiable {
    case coach, balanced, highProtein, lowCarb, custom
    var id: String { rawValue }
    var label: String {
        switch self {
        case .coach: return "Coach recommended"
        case .balanced: return "Balanced (30/40/30)"
        case .highProtein: return "High protein (40/35/25)"
        case .lowCarb: return "Lower carb (35/25/40)"
        case .custom: return "Custom"
        }
    }
    var split: (Double, Double, Double)? {
        switch self {
        case .balanced: return (0.30, 0.40, 0.30)
        case .highProtein: return (0.40, 0.35, 0.25)
        case .lowCarb: return (0.35, 0.25, 0.40)
        case .custom, .coach: return nil
        }
    }
    static func matching(_ p: UserProfile) -> MacroPreset {
        if p.useCoachMacros { return .coach }
        return allCases.first { preset in
            guard let s = preset.split else { return false }
            return abs(s.0 - p.proteinPct) < 0.001 && abs(s.1 - p.carbsPct) < 0.001 && abs(s.2 - p.fatPct) < 0.001
        } ?? .custom
    }
    func apply(to p: UserProfile) {
        p.useCoachMacros = self == .coach
        guard let s = split else { return }
        p.proteinPct = s.0; p.carbsPct = s.1; p.fatPct = s.2
    }
}

/// Plain JSON copy of everything, for her own records.
enum DataExport {
    static func make(context: ModelContext) -> URL? {
        let iso = ISO8601DateFormatter()
        let foods = (try? context.fetch(FetchDescriptor<FoodEntry>(sortBy: [SortDescriptor(\.loggedAt)]))) ?? []
        let weights = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let workouts = (try? context.fetch(FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.startedAt)]))) ?? []
        let json: [String: Any] = [
            "exported": iso.string(from: Date()),
            "food": foods.map { e -> [String: Any] in ["date": iso.string(from: e.loggedAt), "meal": e.mealRaw, "name": e.name, "amount": e.amountLabel,
                                 "calories": e.kcal, "protein_g": e.protein, "carbs_g": e.carbs, "fat_g": e.fat] },
            "weight": weights.map { w -> [String: Any] in ["date": iso.string(from: w.date), "kg": w.kg] },
            "workouts": workouts.filter { !$0.isActive }.map { w -> [String: Any] in
                ["name": w.name, "start": iso.string(from: w.startedAt), "minutes": Int(w.duration / 60),
                 "calories": w.activeCalories,
                 "exercises": w.orderedExercises.map { e -> [String: Any] in
                     ["name": e.name, "sets": e.orderedSets.map { s -> [String: Any] in ["kg": s.weightKg, "reps": s.reps, "type": s.kindRaw] }]
                 }]
            },
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) else { return nil }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Balance export.json")
        try? data.write(to: url)
        return url
    }
}


/// Settings › Barcodes: built-in offline list, optional online lookup.
struct BarcodeSettingsView: View {
    @AppStorage(BarcodeDatabase.onlineKey) private var online = false
    @State private var count = 0

    var body: some View {
        Form {
            Section {
                Text(count > 0 ? "\(count.formatted()) US grocery products from the USDA and Open Food Facts, stored on your iPhone. Scans work offline and nothing is sent anywhere."
                     : "The built-in list isn't in this build. Scans use online lookup.")
                    .font(.subheadline)
            } header: { Text("Built-in barcode list") }
            Section {
                Toggle("Also look up online", isOn: $online)
            } footer: {
                Text("If a barcode isn't in the built-in list, ask Open Food Facts, a free shared database. Only the barcode number is sent.")
            }
            Section {
                Text("Not found? Snap the nutrition label or type it in. It's saved for next time.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Barcodes")
        .navigationBarTitleDisplayMode(.inline)
        .task { count = await Task.detached { BarcodeDatabase.shared.count }.value }
    }
}
