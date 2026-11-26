import SwiftData
import SwiftUI

struct SettingsView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var editGoals = false
    @State private var confirmErase = false
    @State private var exportURL: URL?
    @State private var showAssessment = false

    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { editGoals = true } label: {
                        HStack(spacing: 14) {
                            Image(systemName: "target")
                                .font(.title3.weight(.semibold)).foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(targets.calories) cal a day").font(.headline).foregroundStyle(.primary)
                                Text(goalSummary).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                    }
                }

                Section {
                    Button { showAssessment = true } label: {
                        Label(profile.assessment == nil ? "Take the fitness assessment" : "Retake the fitness assessment", systemImage: "list.clipboard")
                    }
                    if let a = profile.assessment {
                        LabeledContent("Level", value: a.level.label)
                        LabeledContent(a.allGoals.count > 1 ? "Goals" : "Goal", value: a.allGoals.map(\.label).joined(separator: ", "))
                    }
                    NavigationLink { EquipmentListView(profile: profile) } label: {
                        Label("Equipment and places", systemImage: "dumbbell")
                    }
                    NavigationLink { CardioGearView(metric: profile.usesMetric) } label: {
                        Label("Cardio machines at home", systemImage: "figure.walk.treadmill")
                    }
                } header: {
                    Text("Training")
                } footer: {
                    Text("Updating your assessment or equipment adjusts your plan and keeps your progress.")
                }

                Section("Nutrition") {
                    Picker("Macro split", selection: macroPreset) {
                        ForEach(MacroPreset.allCases) { Text($0.label).tag($0) }
                    }
                    LabeledContent("Protein", value: "\(targets.proteinG) g")
                    LabeledContent("Carbs", value: "\(targets.carbsG) g")
                    LabeledContent("Fat", value: "\(targets.fatG) g")
                    Toggle("Add exercise calories to budget", isOn: $profile.addExerciseCalories)
                }

                Section {
                    Toggle("Hide numbers on Lock Screen", isOn: Binding(
                        get: { AppGroup.defaults.bool(forKey: AppGroup.hideOnLockKey) },
                        set: { AppGroup.defaults.set($0, forKey: AppGroup.hideOnLockKey); WidgetSync.update(context) }))
                } header: {
                    Text("Widgets")
                } footer: {
                    Text("Add Balance widgets from your Home Screen or Lock Screen: touch and hold, tap Edit, then Add Widget. Control Center buttons are under Add a Control.")
                }

                Section("Units") {
                    Picker("Weight", selection: $profile.usesMetric) {
                        Text("Pounds").tag(false)
                        Text("Kilograms").tag(true)
                    }
                }

                Section {
                    Toggle(isOn: Binding(get: { profile.healthEnabled }, set: { setHealth($0) })) {
                        Label("Apple Health", systemImage: "heart.fill")
                    }
                    .disabled(!HealthManager.shared.isAvailable)
                } header: {
                    Text("Connections")
                } footer: {
                    Text("Saves food, weight and workouts to Health, and reads steps, active calories and weight from your scale or watch. You can fine-tune this in the Health app under Sharing → Apps → Balance.")
                }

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
                } header: {
                    Text("Your data")
                } footer: {
                    Text("Everything you log, including your assessment and health answers, stays on this iPhone. Balance has no account and no servers. The coach's AI runs on your iPhone. The only thing that ever goes online is a scanned barcode number, to look up the food.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Me")
            .fullScreenCover(isPresented: $showAssessment) { AssessmentFlow(profile: profile) }
            .sheet(isPresented: $editGoals) {
                NavigationStack { GoalsEditor(profile: profile) }
            }
            .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase all data", role: .destructive, action: eraseAll)
            } message: {
                Text("This deletes all food, workouts, routines, plans, equipment and weigh-ins from this iPhone. It can't be undone. Data already saved in Apple Health stays there.")
            }
        }
    }

    private var goalSummary: String {
        let change = profile.weeklyChangeKg
        let pace = Units.weight(abs(change), metric: profile.usesMetric)
        let verb = change < -0.01 ? "Lose \(pace)/week" : change > 0.01 ? "Gain \(pace)/week" : "Maintain weight"
        return "\(verb) · goal \(Units.weight(profile.goalWeightKg, metric: profile.usesMetric))"
    }

    private var macroPreset: Binding<MacroPreset> {
        Binding(get: { MacroPreset.matching(profile) }, set: { $0.apply(to: profile) })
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
