import SwiftData
import SwiftUI

struct TodayView: View {
    @Bindable var profile: UserProfile
    var openTab: (AppTab) -> Void = { _ in }
    @State private var day = Date().startOfDay

    var body: some View {
        NavigationStack {
            DayDiary(profile: profile, day: day, openTab: openTab)
                .id(day)
                .screenBackground()
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { ProfileButton(profile: profile) }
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
    var openTab: (AppTab) -> Void = { _ in }
    @AppStorage("todayDetailed") private var detailed = true
    @AppStorage(NoNumbers.key) private var noNumbers = false
    @State private var macroFocus: MacroKind?
    @Environment(\.modelContext) private var context
    @Query private var entries: [FoodEntry]
    @Query private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    @State private var addingMeal: Meal?
    @State private var editing: FoodEntry?
    @State private var showWeight = false
    @State private var showDrinks = false
    @State private var activeCalories: Double = 0
    @State private var steps: Double = 0

    init(profile: UserProfile, day: Date, openTab: @escaping (AppTab) -> Void = { _ in }) {
        self.profile = profile
        self.day = day
        self.openTab = openTab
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

    private var greeting: String {
        let cal = Calendar.current
        guard cal.isDateInToday(day) else { return day.formatted(.dateTime.weekday(.wide)) }
        let hour = cal.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let first = profile.name.split(separator: " ").first.map(String.init) ?? ""
        return first.isEmpty ? part : "\(part), \(first)"
    }

    private var weighInDue: Bool {
        Calendar.current.isDateInToday(day) && WeighInSchedule.load().isDue(lastWeighIn: weights.first?.date)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                ThemeBanner(title: greeting, subtitle: day.formatted(.dateTime.month(.wide).day()))

                if Calendar.current.isDateInToday(day) {
                    TodayCoachCard(didWorkout: !workouts.isEmpty, openTab: openTab)
                }

                if noNumbers {
                    PlateCard(entries: entries, targets: targets)
                } else if detailed {
                    CalorieSummaryCard(budget: budget, eaten: eaten, exercise: exercise,
                                       showsExercise: profile.addExerciseCalories,
                                       protein: entries.reduce(0) { $0 + $1.protein },
                                       carbs: entries.reduce(0) { $0 + $1.carbs },
                                       fat: entries.reduce(0) { $0 + $1.fat },
                                       targets: targets,
                                       openMacro: { macroFocus = $0 })
                } else {
                    SimpleCalorieCard(budget: budget, eaten: eaten)
                }

                if weighInDue {
                    WeightCard(latest: weights.first, metric: profile.usesMetric, due: true) { showWeight = true }
                }

                if profile.healthEnabled && detailed {
                    ActivityRow(steps: steps, activeCalories: activeCalories)
                }

                if Calendar.current.isDateInToday(day) {
                    WaterCard(metric: profile.usesMetric, weightKg: weights.first?.kg ?? profile.startWeightKg)
                }

                MealsCard(entries: entries, detailed: detailed,
                          add: { addingMeal = $0 },
                          edit: { editing = $0 },
                          delete: { FoodLog.delete($0, in: context) },
                          copyYesterday: { copyYesterday($0) })

                if !workouts.isEmpty && detailed {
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

                if !weighInDue && detailed {
                    WeightCard(latest: weights.first, metric: profile.usesMetric, due: false) { showWeight = true }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottomTrailing) {
            Menu {
                Button("Log food", systemImage: "fork.knife") { addingMeal = Meal.now }
                Button("Log a drink", systemImage: "cup.and.saucer") { showDrinks = true }
                Button("Log a weigh-in", systemImage: "scalemass") { showWeight = true }
                Button("Start a workout or walk", systemImage: "figure.run") { openTab(.workout) }
            } label: {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(Color.brand, in: Circle())
                    .shadow(color: Color.brand.opacity(0.35), radius: 12, y: 6)
            }
            .padding(20)
            .accessibilityLabel("Add")
        }
        .sheet(item: $addingMeal) { meal in
            AddFoodView(day: day, meal: meal)
        }
        .sheet(isPresented: $showDrinks) {
            DrinksHubView(meal: Meal.now, day: day, metric: profile.usesMetric)
        }
        .sheet(item: $editing) { entry in
            NavigationStack { EditEntryView(entry: entry) }
        }
        .sheet(item: $macroFocus) { kind in
            MacroBreakdownView(kind: kind, entries: entries, targets: targets)
                .presentationDetents([.medium, .large])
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

/// Simple view: one line for food, no rings or macro bars.
struct SimpleCalorieCard: View {
    var budget: Double
    var eaten: Double

    var body: some View {
        let left = budget - eaten
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(abs(left).whole).font(.number(28, weight: .bold))
                Text(left < 0 ? "calories over" : "calories left").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Text("\(eaten.whole) eaten").font(.subheadline).foregroundStyle(.secondary)
            }
            ProgressView(value: min(1, budget > 0 ? eaten / budget : 0)).tint(left < 0 ? .red : Color.brand)
        }
        .card()
    }
}

/// Her coach's note for today, with a shortcut to the workout and the chat.
struct TodayCoachCard: View {
    var didWorkout: Bool
    var openTab: (AppTab) -> Void
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse) private var finished: [Workout]

    var body: some View {
        let p = CoachSettings.shared.persona
        HStack(alignment: .top, spacing: 12) {
            Image(p.headshot).resizable().scaledToFill().frame(width: 52, height: 52).clipShape(Circle())
                .background(p.tint, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(p.name).font(.subheadline.weight(.bold)).foregroundStyle(p.accent)
                Text(message(p)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if !didWorkout {
                        Button("See workout") { openTab(.workout) }.buttonStyle(.soft)
                    }
                    Button("Ask \(p.name)") { openTab(.coach) }.buttonStyle(.soft)
                }
            }
            Spacer(minLength: 0)
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous).stroke(p.accent.opacity(0.35), lineWidth: 1.5))
    }

    private func message(_ p: CoachPersona) -> String {
        if didWorkout { return p.afterWorkout }
        guard let plan = Coach.plan(in: context), let next = plan.nextDay else { return p.greeting }
        let last = finished.first?.startedAt
        let daysSince = last.map { Calendar.current.dateComponents([.day], from: $0.startOfDay, to: Date().startOfDay).day ?? 0 } ?? 0
        if daysSince >= 3 { return p.missedDay + " Up next: \(next.name)." }
        if next.isActive { return p.restDay }
        return "\(p.greeting) Up next: \(next.name)."
    }
}

struct CalorieSummaryCard: View {
    var budget: Double
    var eaten: Double
    var exercise: Double
    var showsExercise: Bool
    var protein: Double
    var carbs: Double
    var fat: Double
    var targets: DailyTargets
    var openMacro: (MacroKind) -> Void = { _ in }

    private var remaining: Double { budget - eaten }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                ZStack {
                    ProgressRing(progress: budget > 0 ? eaten / budget : 0, lineWidth: 13,
                                 tint: remaining < 0 ? .red : Color.brand)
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
            HStack(spacing: 8) {
                macroButton(.protein, value: protein, target: targets.proteinG)
                macroButton(.carbs, value: carbs, target: targets.carbsG)
                macroButton(.fat, value: fat, target: targets.fatG)
            }
        }
        .card(padding: 20)
    }

    private func macroButton(_ kind: MacroKind, value: Double, target: Int) -> some View {
        Button { openMacro(kind) } label: {
            MacroBar(label: kind.label, value: value, target: target, color: kind.color, showsChevron: true)
                .padding(10)
                .background(kind.color.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows which foods added up to this")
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
        HStack(spacing: 18) {
            Label { Text("\(steps.whole) steps").font(.subheadline.weight(.semibold)) } icon: {
                Image(systemName: "figure.walk").foregroundStyle(Color.brand)
            }
            Label { Text("\(activeCalories.whole) active cal").font(.subheadline.weight(.semibold)) } icon: {
                Image(systemName: "flame.fill").foregroundStyle(Color.brand)
            }
            Spacer(minLength: 0)
        }
        .card(padding: 14)
    }

    private func tile(symbol: String, value: String, caption: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 36, height: 36)
                .background(Color.brand.opacity(0.12), in: Circle())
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
                    .foregroundStyle(Color.brand)
                    .frame(width: 30, height: 30)
                    .background(Color.brand.opacity(0.12), in: Circle())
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
                        .background(Color.brand.opacity(0.12), in: Circle())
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
                        if !NoNumbers.isOn { Text(entry.kcal.whole).font(.number(15, weight: .medium)) }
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
    var due = false
    var log: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "scalemass")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 36, height: 36)
                .background(Color.brand.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                if due {
                    Text("Weigh-in day").font(.headline)
                    Text(latest.map { "Last: \(Units.weight($0.kg, metric: metric)), \($0.date.formatted(.relative(presentation: .named)))" } ?? "Log your first weigh-in")
                        .font(.caption).foregroundStyle(.secondary)
                } else if let latest {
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

// MARK: - Macros

enum MacroKind: String, Identifiable, CaseIterable {
    case protein, carbs, fat
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var color: Color {
        switch self {
        case .protein: return .protein
        case .carbs: return .carbs
        case .fat: return .fat
        }
    }
    func grams(_ e: FoodEntry) -> Double {
        switch self {
        case .protein: return e.protein
        case .carbs: return e.carbs
        case .fat: return e.fat
        }
    }
    func target(_ t: DailyTargets) -> Int {
        switch self {
        case .protein: return t.proteinG
        case .carbs: return t.carbsG
        case .fat: return t.fatG
        }
    }
    var why: String {
        switch self {
        case .protein: return "Protein keeps you full and protects muscle, especially while losing fat."
        case .carbs: return "Carbs are your main fuel for workouts and walks."
        case .fat: return "Fat helps you absorb vitamins and keeps meals satisfying."
        }
    }
}

/// Which foods made up today's protein, carbs or fat.
struct MacroBreakdownView: View {
    @State var kind: MacroKind
    let entries: [FoodEntry]
    let targets: DailyTargets
    @Environment(\.dismiss) private var dismiss

    private var total: Double { entries.reduce(0) { $0 + kind.grams($1) } }
    private var ranked: [FoodEntry] { entries.filter { kind.grams($0) >= 0.5 }.sorted { kind.grams($0) > kind.grams($1) } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Nutrient", selection: $kind) {
                        ForEach(MacroKind.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    let target = Double(kind.target(targets))
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(total.whole) g").font(.number(32, weight: .bold))
                            Text("of \(Int(target)) g").foregroundStyle(.secondary)
                        }
                        ProgressView(value: min(1, target > 0 ? total / target : 0)).tint(kind.color)
                        Text(total >= target ? "Goal reached." : "\(max(0, target - total).whole) g to go.")
                            .font(.subheadline.weight(.semibold))
                        Text(kind.why).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                Section(ranked.isEmpty ? "Nothing logged yet" : "Biggest sources") {
                    ForEach(ranked) { e in
                        let g = kind.grams(e)
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text("\(e.meal.label) · \(e.amountLabel)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            Text("\(g.whole) g").font(.number(16)).foregroundStyle(kind.color)
                            Text(total > 0 ? "\(Int((g / total * 100).rounded()))%" : "").font(.caption).foregroundStyle(.secondary)
                                .frame(width: 36, alignment: .trailing)
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(kind.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
        }
    }
}

// MARK: - All meals in one card

struct MealsCard: View {
    let entries: [FoodEntry]
    var detailed: Bool
    var add: (Meal) -> Void
    var edit: (FoodEntry) -> Void
    var delete: (FoodEntry) -> Void
    var copyYesterday: (Meal) -> Void
    @AppStorage(NoNumbers.key) private var noNumbers = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Meals").font(.headline)
                Spacer()
                if !noNumbers {
                    Text("\(entries.reduce(0) { $0 + $1.kcal }.whole) cal").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .padding(.bottom, 6)
            ForEach(Meal.allCases) { meal in
                let items = entries.filter { $0.meal == meal }
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: meal.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand).frame(width: 24)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(meal.label).font(.subheadline.weight(.semibold))
                        if !items.isEmpty {
                            Text(noNumbers ? "\(items.count) item\(items.count == 1 ? "" : "s")" : "\(items.reduce(0) { $0 + $1.kcal }.whole) cal · \(items.count) item\(items.count == 1 ? "" : "s")")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Menu {
                        Button("Add food", systemImage: "plus") { add(meal) }
                        Button("Copy from yesterday", systemImage: "doc.on.doc") { copyYesterday(meal) }
                    } label: {
                        Image(systemName: "ellipsis").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            .frame(width: 32, height: 40)
                    }
                    .accessibilityLabel("More for \(meal.label)")
                    Button { add(meal) } label: {
                        Image(systemName: "plus").font(.subheadline.weight(.bold))
                            .frame(width: 34, height: 34)
                            .background(Color.brand.opacity(0.12), in: Circle())
                    }
                    .accessibilityLabel("Add to \(meal.label)")
                }
                .padding(.vertical, 8)
                if detailed {
                    ForEach(items) { entry in
                        Button { edit(entry) } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.name).font(.subheadline).lineLimit(1)
                                    Text([entry.brand, entry.amountLabel].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                if !noNumbers { Text(entry.kcal.whole).font(.number(15, weight: .medium)) }
                            }
                            .padding(.vertical, 6)
                            .padding(.leading, 34)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { edit(entry) }
                            Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                        }
                    }
                }
            }
        }
        .card(padding: 14)
    }
}
