import SwiftData
import SwiftUI

struct TodayView: View {
    @Bindable var profile: UserProfile
    @State private var day = Date().startOfDay

    var body: some View {
        NavigationStack {
            DayDiary(profile: profile, day: day)
                .id(day)
                .screenBackground()
                .toolbar {
                    ToolbarItem(placement: .principal) { dayPicker }
                }
                .navigationBarTitleDisplayMode(.inline)
        }
    }

    private var dayPicker: some View {
        HStack(spacing: 4) {
            Button { withAnimation(.snappy) { day = day.adding(days: -1) } } label: {
                Image(systemName: "chevron.left").font(.subheadline.weight(.semibold)).frame(width: 32, height: 32)
            }
            Text(title(for: day))
                .font(.headline)
                .frame(minWidth: 120)
                .contentTransition(.opacity)
                .onTapGesture { withAnimation(.snappy) { day = Date().startOfDay } }
            Button { withAnimation(.snappy) { day = day.adding(days: 1) } } label: {
                Image(systemName: "chevron.right").font(.subheadline.weight(.semibold)).frame(width: 32, height: 32)
            }
            .disabled(day >= Date().startOfDay)
        }
    }

    private func title(for day: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(day) { return "Today" }
        if cal.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

/// Everything logged on one day.
struct DayDiary: View {
    @Bindable var profile: UserProfile
    let day: Date
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    @State private var addingMeal: Meal?
    @State private var editing: FoodEntry?
    @State private var showWeight = false
    @State private var activeCalories: Double = 0
    @State private var steps: Double = 0

    init(profile: UserProfile, day: Date) {
        self.profile = profile
        self.day = day
        let start = day.startOfDay
        let end = start.adding(days: 1)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.day >= start && $0.day < end }, sort: \FoodEntry.loggedAt)
        _workouts = Query(filter: #Predicate<Workout> { $0.startedAt >= start && $0.startedAt < end && $0.endedAt != nil },
                          sort: \Workout.startedAt)
    }

    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }
    private var eaten: Double { entries.reduce(0) { $0 + $1.kcal } }
    private var exercise: Double {
        if profile.healthEnabled && activeCalories > 0 { return activeCalories }
        return workouts.reduce(0) { $0 + $1.activeCalories }
    }
    private var budget: Double { Double(targets.calories) + (profile.addExerciseCalories ? exercise : 0) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                CalorieSummaryCard(budget: budget, eaten: eaten, exercise: exercise,
                                   showsExercise: profile.addExerciseCalories,
                                   protein: entries.reduce(0) { $0 + $1.protein },
                                   carbs: entries.reduce(0) { $0 + $1.carbs },
                                   fat: entries.reduce(0) { $0 + $1.fat },
                                   targets: targets)

                if profile.healthEnabled {
                    ActivityRow(steps: steps, activeCalories: activeCalories)
                }

                ForEach(Meal.allCases) { meal in
                    MealCard(meal: meal,
                             entries: entries.filter { $0.meal == meal },
                             add: { addingMeal = meal },
                             edit: { editing = $0 },
                             delete: { FoodLog.delete($0, in: context) },
                             copyYesterday: { copyYesterday(meal) })
                }

                if !workouts.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        SectionTitle(title: "Workouts")
                        ForEach(workouts) { w in
                            NavigationLink { WorkoutDetailView(workout: w, profile: profile) } label: {
                                WorkoutSummaryRow(workout: w, metric: profile.usesMetric)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                WeightCard(latest: weights.first, metric: profile.usesMetric) { showWeight = true }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottomTrailing) {
            Button { addingMeal = Meal.now } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Color.accentColor, in: Circle())
                    .shadow(color: Color.accentColor.opacity(0.35), radius: 12, y: 6)
            }
            .padding(20)
            .accessibilityLabel("Log food")
        }
        .sheet(item: $addingMeal) { meal in
            AddFoodView(day: day, meal: meal)
        }
        .sheet(item: $editing) { entry in
            NavigationStack { EditEntryView(entry: entry) }
        }
        .sheet(isPresented: $showWeight) {
            LogWeightView(profile: profile, current: weights.first?.kg ?? profile.startWeightKg)
                .presentationDetents([.medium])
        }
        .task(id: profile.healthEnabled) {
            activeCalories = await HealthManager.shared.activeCalories(on: day)
            steps = await HealthManager.shared.steps(on: day)
        }
    }

    private func copyYesterday(_ meal: Meal) {
        let start = day.adding(days: -1).startOfDay
        let end = day.startOfDay
        let mealRaw = meal.rawValue
        let old = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate {
            $0.day >= start && $0.day < end && $0.mealRaw == mealRaw
        }))) ?? []
        if old.isEmpty { Haptics.warning(); return }
        FoodLog.copy(old, to: day, meal: meal, in: context)
        Haptics.success()
    }
}

// MARK: - Calorie summary

struct CalorieSummaryCard: View {
    var budget: Double
    var eaten: Double
    var exercise: Double
    var showsExercise: Bool
    var protein: Double
    var carbs: Double
    var fat: Double
    var targets: DailyTargets

    private var remaining: Double { budget - eaten }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                ZStack {
                    ProgressRing(progress: budget > 0 ? eaten / budget : 0, lineWidth: 13,
                                 tint: remaining < 0 ? .red : .accentColor)
                    VStack(spacing: 0) {
                        Text(abs(remaining).whole)
                            .font(.number(30, weight: .bold))
                            .contentTransition(.numericText())
                        Text(remaining < 0 ? "over" : "left")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 128, height: 128)

                VStack(alignment: .leading, spacing: 12) {
                    row("Budget", budget, symbol: "flag")
                    row("Eaten", eaten, symbol: "fork.knife")
                    if showsExercise {
                        row("Exercise", exercise, symbol: "flame")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 14) {
                MacroBar(label: "Protein", value: protein, target: targets.proteinG, color: .protein)
                MacroBar(label: "Carbs", value: carbs, target: targets.carbsG, color: .carbs)
                MacroBar(label: "Fat", value: fat, target: targets.fatG, color: .fat)
            }
        }
        .card(padding: 20)
    }

    private func row(_ label: String, _ value: Double, symbol: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(value.whole).font(.number(17)).contentTransition(.numericText())
                Text(label).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ActivityRow: View {
    var steps: Double
    var activeCalories: Double

    var body: some View {
        HStack(spacing: 12) {
            tile(symbol: "figure.walk", value: steps.whole, caption: "Steps")
            tile(symbol: "flame.fill", value: activeCalories.whole, caption: "Active cal")
        }
    }

    private func tile(symbol: String, value: String, caption: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            StatValue(value: value, caption: caption)
            Spacer(minLength: 0)
        }
        .card(padding: 12)
    }
}

// MARK: - Meals

struct MealCard: View {
    let meal: Meal
    let entries: [FoodEntry]
    var add: () -> Void
    var edit: (FoodEntry) -> Void
    var delete: (FoodEntry) -> Void
    var copyYesterday: () -> Void

    private var total: Double { entries.reduce(0) { $0 + $1.kcal } }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: meal.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 30, height: 30)
                    .background(Color.accentColor.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(meal.label).font(.headline)
                    if !entries.isEmpty {
                        Text("\(total.whole) cal").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Menu {
                    Button("Add food", systemImage: "plus", action: add)
                    Button("Copy from yesterday", systemImage: "doc.on.doc", action: copyYesterday)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.subheadline.weight(.bold))
                        .frame(width: 32, height: 32)
                        .background(Color.accentColor.opacity(0.12), in: Circle())
                }
                .accessibilityLabel("Add to \(meal.label)")
            }
            .padding(.bottom, entries.isEmpty ? 0 : 6)

            ForEach(entries) { entry in
                Divider().padding(.leading, 40)
                Button { edit(entry) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.name).font(.subheadline).lineLimit(1)
                            Text([entry.brand, entry.amountLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(entry.kcal.whole).font(.number(15, weight: .medium))
                    }
                    .padding(.vertical, 10)
                    .padding(.leading, 40)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { edit(entry) }
                    Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                }
            }
        }
        .card(padding: 14)
    }
}

// MARK: - Weight

struct WeightCard: View {
    var latest: WeightEntry?
    var metric: Bool
    var log: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "scalemass")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                if let latest {
                    Text(Units.weight(latest.kg, metric: metric)).font(.number(17))
                    Text("Last weigh-in \(latest.date.formatted(.relative(presentation: .named)))")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Weight").font(.headline)
                    Text("Log a weigh-in to track progress").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Button("Log", action: log).buttonStyle(.soft)
        }
        .card(padding: 14)
    }
}

struct LogWeightView: View {
    @Bindable var profile: UserProfile
    var current: Double
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var value: Double = 0
    @State private var date = Date()

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    DecimalField(placeholder: "0", value: $value, font: .number(44, weight: .bold), alignment: .center)
                        .frame(maxWidth: 180)
                    Text(Units.weightUnit(metric: profile.usesMetric)).font(.title3).foregroundStyle(.secondary)
                }
                Stepper("Adjust", onIncrement: { value += profile.usesMetric ? 0.1 : 0.2 },
                        onDecrement: { value -= profile.usesMetric ? 0.1 : 0.2 })
                    .labelsHidden()
                DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: [.date])
                    .padding(.horizontal)
                Spacer()
                Button("Save weight") {
                    let entry = WeightEntry(date: date, kg: Units.kg(from: value, metric: profile.usesMetric))
                    context.insert(entry)
                    HealthManager.shared.save(weight: entry)
                    Haptics.success()
                    dismiss()
                }
                .buttonStyle(.primary)
                .disabled(value <= 0)
            }
            .padding(20)
            .navigationTitle("Log weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { value = (Units.weightValue(current, metric: profile.usesMetric) * 10).rounded() / 10 }
        }
    }
}
