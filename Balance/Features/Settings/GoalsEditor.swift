import SwiftData
import SwiftUI

enum GoalDirection: String, CaseIterable, Identifiable {
    case lose, maintain, gain
    var id: String { rawValue }
    var label: String {
        switch self {
        case .lose: return "Lose weight"
        case .maintain: return "Maintain"
        case .gain: return "Build muscle"
        }
    }
    var symbol: String {
        switch self {
        case .lose: return "arrow.down.right"
        case .maintain: return "equal"
        case .gain: return "arrow.up.right"
        }
    }
    static func of(_ p: UserProfile) -> GoalDirection {
        p.weeklyChangeKg < -0.01 ? .lose : p.weeklyChangeKg > 0.01 ? .gain : .maintain
    }
    /// Signed weekly change used when this goal is first picked.
    var defaultChange: Double {
        switch self {
        case .lose: return -paces[1]
        case .maintain: return 0
        case .gain: return paces[0]
        }
    }
    /// Pace choices in kg per week.
    var paces: [Double] {
        switch self {
        case .lose: return [0.25, 0.5, 0.75, 1.0].map { $0 * 0.4536 }
        case .maintain: return [0]
        case .gain: return [0.25, 0.5].map { $0 * 0.4536 }
        }
    }
}

/// Height input in feet/inches or centimeters.
struct HeightPicker: View {
    @Binding var cm: Double
    var metric: Bool

    var body: some View {
        if metric {
            Picker("Height", selection: Binding(get: { Int(cm.rounded()) }, set: { cm = Double($0) })) {
                ForEach(120...220, id: \.self) { Text("\($0) cm").tag($0) }
            }
        } else {
            let inches = Binding(get: { Int((cm / 2.54).rounded()) }, set: { cm = Double($0) * 2.54 })
            Picker("Height", selection: inches) {
                ForEach(48...90, id: \.self) { Text("\($0 / 12)′ \($0 % 12)″").tag($0) }
            }
        }
    }
}

/// Weight input that shows lb or kg but stores kg.
struct WeightInput: View {
    var label: String
    @Binding var kg: Double
    var metric: Bool

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            DecimalField(placeholder: "0",
                         value: Binding(get: { (Units.weightValue(kg, metric: metric) * 10).rounded() / 10 },
                                        set: { kg = Units.kg(from: $0, metric: metric) }),
                         suffix: Units.weightUnit(metric: metric))
                .frame(maxWidth: 140)
        }
    }
}

struct GoalsEditor: View {
    @Bindable var profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var useOverride = false
    @State private var overrideValue: Double = 0

    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }
    private var direction: Binding<GoalDirection> {
        Binding(get: { GoalDirection.of(profile) }, set: { profile.weeklyChangeKg = $0.defaultChange })
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 4) {
                    Text("\(targets.calories)").font(.number(44, weight: .bold)).contentTransition(.numericText())
                    Text("calories a day").font(.subheadline).foregroundStyle(.secondary)
                    Text("About \(targets.maintenance) to maintain").font(.caption).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .animation(.smooth, value: targets.calories)
            }

            Section("Goal") {
                Picker("Goal", selection: direction) {
                    ForEach(GoalDirection.allCases) { Text($0.label).tag($0) }
                }
                let dir = GoalDirection.of(profile)
                if dir != .maintain {
                    Picker("Pace", selection: $profile.weeklyChangeKg) {
                        ForEach(dir.paces, id: \.self) { pace in
                            let signed = dir == .lose ? -pace : pace
                            Text("\(Units.weight(pace, metric: profile.usesMetric, decimals: 2)) per week").tag(signed)
                        }
                    }
                }
                WeightInput(label: "Goal weight", kg: $profile.goalWeightKg, metric: profile.usesMetric)
            }

            Section("About you") {
                Picker("Sex", selection: Binding(get: { profile.sex }, set: { profile.sex = $0 })) {
                    ForEach(Sex.allCases) { Text($0.label).tag($0) }
                }
                Picker("Birth year", selection: $profile.birthYear) {
                    ForEach((1930...2012).reversed(), id: \.self) { Text(String($0)).tag($0) }
                }
                HeightPicker(cm: $profile.heightCm, metric: profile.usesMetric)
                WeightInput(label: "Starting weight", kg: $profile.startWeightKg, metric: profile.usesMetric)
                Picker("Activity", selection: Binding(get: { profile.activity }, set: { profile.activity = $0 })) {
                    ForEach(ActivityLevel.allCases) { Text($0.label).tag($0) }
                }
            }

            Section {
                Toggle("Set my own calorie budget", isOn: $useOverride)
                if useOverride {
                    HStack {
                        Text("Daily calories")
                        Spacer()
                        DecimalField(placeholder: "\(targets.calories)", value: $overrideValue, suffix: "cal").frame(maxWidth: 140)
                    }
                }
            } footer: {
                Text("Your budget is worked out from your details using the Mifflin–St Jeor formula. Check with your doctor before big diet changes.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Goals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
        .onAppear {
            useOverride = profile.calorieOverride != nil
            overrideValue = Double(profile.calorieOverride ?? targets.calories)
        }
        .onChange(of: useOverride) { _, on in profile.calorieOverride = on ? Int(overrideValue) : nil }
        .onChange(of: overrideValue) { _, v in if useOverride && v >= 800 { profile.calorieOverride = Int(v) } }
    }
}
