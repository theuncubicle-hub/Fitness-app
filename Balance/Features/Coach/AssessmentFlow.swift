import SwiftData
import SwiftUI

/// The fitness and health assessment. Builds her level, equipment profile and plan.
struct AssessmentFlow: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \EquipmentProfile.createdAt) private var equipmentProfiles: [EquipmentProfile]

    @State private var a = Assessment()
    @State private var step = 0
    @State private var homeEquipment: Set<String> = []
    @State private var gymEquipment: Set<String> = Set(EquipmentKind.fullGym.map(\.rawValue))
    @State private var dumbbellMax: Double = 0
    @State private var homeWeights = OwnedWeights()
    @State private var builtPlan: TrainingPlan?
    @State private var gear = CardioGear()

    private enum Step: Int, CaseIterable { case goal, experience, experience2, schedule, body, place, equipment, health, nutrition, result }
    private var current: Step { Step(rawValue: step) ?? .goal }
    private var showsGym: Bool { a.places.contains(.gym) }
    private var showsHome: Bool { a.places.contains(.home) || a.places.contains(.outdoors) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ProgressView(value: Double(step), total: Double(Step.allCases.count - 1))
                    .tint(Color.brand)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        content
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 24)
                    .id(step)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .opacity))
                }
                .scrollDismissesKeyboard(.interactively)
                footer
            }
            .screenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if step > 0 && current != .result {
                        Button { withAnimation(.snappy) { step -= 1 } } label: { Image(systemName: "chevron.left") }
                    } else if current != .result {
                        Button("Later") { dismiss() }
                    }
                }
                if isOptional {
                    ToolbarItem(placement: .topBarTrailing) { Button("Skip") { next() } }
                }
            }
        }
        .onAppear(perform: load)
    }

    private var isOptional: Bool { [.health, .nutrition].contains(current) }

    @ViewBuilder private var content: some View {
        switch current {
        case .goal: goalStep
        case .experience: experienceStep
        case .experience2: experienceStep2
        case .schedule: scheduleStep
        case .body: bodyStep
        case .place: placeStep
        case .equipment: equipmentStep
        case .health: healthStep
        case .nutrition: nutritionStep
        case .result: resultStep
        }
    }

    private var footer: some View {
        Button(current == .result ? "Let's go" : current == .nutrition ? "Build my plan" : "Continue") {
            if current == .result { dismiss() } else { next() }
        }
        .buttonStyle(.primary)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }

    private func next() {
        Haptics.tap()
        if current == .nutrition { finish() }
        withAnimation(.snappy) { step = min(step + 1, Step.allCases.count - 1) }
    }

    // MARK: Steps

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.title.weight(.bold))
            Text(subtitle).foregroundStyle(.secondary)
        }
        .padding(.top, 4)
    }

    private var goalStep: some View {
        Group {
            header("What are your goals?", "Pick up to 3. Tap the star on the one that matters most.")
            ForEach(PrimaryGoal.allCases) { g in
                GoalRow(goal: g, selected: pickedGoals.contains(g), isMain: a.goal == g && pickedGoals.contains(g),
                        blocked: isBlocked(g)) { toggleGoal(g) } star: { makeMain(g) }
            }
            if let note = goalNote {
                Label(note, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary)
            }
            Text("What kind of training do you enjoy?").font(.headline).padding(.top, 8)
            ChipGrid(items: TrainingType.allCases, label: \.label, selected: a.trainingTypes) { t in a.trainingTypes.toggle(t) }
        }
    }

    private var pickedGoals: [PrimaryGoal] { a.allGoals }

    private func isBlocked(_ g: PrimaryGoal) -> Bool {
        guard !pickedGoals.contains(g) else { return false }
        // Picking Build muscle with Lose weight is allowed: together they become recomposition.
        let pairsIntoRecomp = (g == .buildMuscle && pickedGoals.contains(.loseWeight)) || (g == .loseWeight && pickedGoals.contains(.buildMuscle))
        if pairsIntoRecomp { return false }
        if pickedGoals.contains(where: { $0.conflicts(with: g) }) { return true }
        return pickedGoals.count >= 3
    }

    private var goalNote: String? {
        if pickedGoals.count >= 3 { return "That's 3 goals. Tap one to remove it before adding another." }
        if pickedGoals.contains(.recomposition) { return PrimaryGoal.recomposition.detail }
        return nil
    }

    private func toggleGoal(_ g: PrimaryGoal) {
        var list = pickedGoals
        if let i = list.firstIndex(of: g) {
            guard list.count > 1 else { return }   // always keep one goal
            list.remove(at: i)
        } else {
            guard !isBlocked(g) else { return }
            list.append(g)
        }
        let main = list.contains(a.goal) ? a.goal : list[0]
        let n = PrimaryGoal.normalized(main: main, others: list.filter { $0 != main })
        a.goal = n.main
        a.moreGoals = n.others
    }

    private func makeMain(_ g: PrimaryGoal) {
        guard pickedGoals.contains(g), a.goal != g else { return }
        let others = pickedGoals.filter { $0 != g }
        a.goal = g
        a.moreGoals = others
    }

    private var experienceStep: some View {
        Group {
            header("Your experience", "No wrong answers. This just tells us where to start.")
            YesNoRow(title: "Have you ever followed a structured workout program?", value: $a.followedProgram)
            YesNoRow(title: "Have you worked with a personal trainer?", value: $a.usedTrainer)
            YesNoRow(title: "Have you done strength training (weights, machines or bands)?", value: $a.didStrengthTraining)
            YesNoRow(title: "Do you know how to do basic exercises like squats and push-ups?", value: $a.knowsBasicExercises)
            YesNoRow(title: "Have you used dumbbells, barbells, bands or machines?", value: $a.usedEquipment)
            YesNoRow(title: "Have you tracked your workouts before?", value: $a.trackedWorkouts)
        }
    }

    private var experienceStep2: some View {
        Group {
            header("A little more", "Almost there.")
            PickerCard(title: "How comfortable are you using gym equipment?", options: Comfort.allCases, label: \.label, selection: $a.gymComfort)
            PickerCard(title: "How long have you exercised consistently?", options: Consistency.allCases, label: \.label, selection: $a.consistency)
            PickerCard(title: "When did you last exercise regularly?", options: LastActive.allCases, label: \.label, selection: $a.lastActive)
            YesNoRow(title: "Do you know how to choose a starting weight?", value: $a.knowsStartingWeight)
            VStack(alignment: .leading, spacing: 8) {
                Text("Which of these are you familiar with? Check all that apply.").font(.subheadline.weight(.semibold))
                ChipGrid(items: Assessment.terms, label: { $0 }, selected: Set(a.knownTerms ?? [])) { term in
                    var set = Set(a.knownTerms ?? [])
                    set.toggle(term)
                    a.knownTerms = Assessment.terms.filter(set.contains)
                    a.knowsSetsReps = set.count >= 3
                }
                Text("Anything you don't know yet, we'll explain as you go.").font(.caption).foregroundStyle(.secondary)
            }
            .card()
        }
    }

    private var scheduleStep: some View {
        Group {
            header("Your schedule", "Be realistic. Consistency beats intensity.")
            StepperCard(title: "Days you exercise now", value: $a.currentDays, range: 0...7, unit: "days")
            StepperCard(title: "Days you'd like to work out", value: $a.targetDays, range: 2...6, unit: "days")
            PickerCard(title: "How long can you work out?", options: [20, 30, 45, 60, 75], label: { "\($0) min" }, selection: $a.sessionMinutes)
            PickerCard(title: "Best time of day", options: PreferredTime.allCases, label: \.label, selection: $a.preferredTime)
        }
    }

    private var bodyStep: some View {
        Group {
            header("How your body feels", "We'll steer around anything that doesn't feel good.")
            PickerCard(title: "Squatting down and standing up", options: Ability.allCases, label: \.label, selection: $a.squat)
            PickerCard(title: "Pushing (like a push-up or pushing a door)", options: Ability.allCases, label: \.label, selection: $a.push)
            PickerCard(title: "Pulling (like rowing or opening a heavy door)", options: Ability.allCases, label: \.label, selection: $a.pull)
            PickerCard(title: "Balancing on one leg", options: Ability.allCases, label: \.label, selection: $a.balance)
            Toggle("I prefer low-impact exercise", isOn: $a.lowImpact).card()
            Text("Any areas to go easy on?").font(.headline).padding(.top, 4)
            ChipGrid(items: Limitation.allCases, label: \.label, selected: a.limitations) { a.limitations.toggle($0) }
            Text("Movements you've been told to avoid").font(.headline).padding(.top, 4)
            ChipGrid(items: AvoidMovement.allCases, label: \.label, selected: a.avoid) { a.avoid.toggle($0) }
            TextField("Past injuries (optional)", text: $a.injuriesNote, axis: .vertical).card()
            TextField("Exercises you dislike (optional)", text: $a.dislikedNote, axis: .vertical).card()
        }
    }

    private var placeStep: some View {
        Group {
            header("Where do you work out?", "Pick all that apply. You can change this later.")
            ForEach([WorkoutPlace.home, .gym, .outdoors]) { p in
                ChoiceRow(title: p.label, symbol: p.symbol, selected: a.places.contains(p)) {
                    var set = a.places
                    if set.contains(p) { if set.count > 1 { set.remove(p) } } else { set.insert(p) }
                    a.places = set
                }
            }
        }
    }

    private var equipmentStep: some View {
        Group {
            header("Your equipment", "Pick what you have. Your workouts will only use these.")
            if showsHome {
                Text(a.places.contains(.home) ? (a.places.contains(.outdoors) ? "At home and what you bring outside" : "At home") : "What can you bring or use outside?").font(.headline)
                EquipmentPicker(selection: $homeEquipment, groups: [.free, .machines])
                if homeEquipment.contains(EquipmentKind.dumbbells.rawValue) || homeEquipment.contains(EquipmentKind.adjustableDumbbells.rawValue) {
                    WeightInput(label: "Heaviest dumbbell", kg: $dumbbellMax, metric: profile.usesMetric).card()
                }
                OwnedWeightsEditor(weights: $homeWeights, selection: homeEquipment, metric: profile.usesMetric)
                if homeEquipment.isEmpty {
                    Text("No equipment is fine. You'll get bodyweight workouts.").font(.footnote).foregroundStyle(.secondary)
                }
            }
            Text("Cardio machines at home").font(.headline).padding(.top, 8)
            Text("A treadmill, walking pad, bike, rower? Your guided walks and cardio will use them.")
                .font(.footnote).foregroundStyle(.secondary)
            CardioGearEditor(gear: $gear, metric: profile.usesMetric)
            if showsGym {
                Text("At the gym").font(.headline).padding(.top, 8)
                Text("We've assumed a typical gym. Remove anything yours doesn't have.").font(.footnote).foregroundStyle(.secondary)
                EquipmentPicker(selection: $gymEquipment)
            }
        }
    }

    private var healthStep: some View {
        Group {
            header("Health (optional)", "This stays on your phone and helps tailor your plan. Skip anything you'd rather not answer.")
            if profile.sex == .female {
                PickerCard(title: "Menopause stage", options: LifeStage.allCases, label: \.label, selection: $a.lifeStage)
                Toggle("Pregnant or had a baby in the last year", isOn: $a.pregnantOrPostpartum).card()
            }
            Toggle("I want to focus on bone health", isOn: $a.boneHealth).card()
            PickerCard(title: "Blood sugar", options: Metabolic.allCases, label: \.label, selection: $a.metabolic)
            TextField("Exercise restrictions from your doctor (optional)", text: $a.doctorRestrictions, axis: .vertical).card()
            Text("Balance gives general wellness guidance, not medical advice.").font(.caption).foregroundStyle(.secondary)
        }
    }

    private var nutritionStep: some View {
        Group {
            header("How you eat (optional)", "For meal ideas, plans and grocery lists.")
            PickerCard(title: "Eating style", options: DietPattern.allCases, label: \.label, selection: $a.diet)
            Text("Allergies").font(.headline)
            ChipGrid(items: Allergen.allCases, label: \.label, selected: a.allergies) { a.allergies.toggle($0) }
            Text("Foods you avoid").font(.headline)
            AvoidFoodsField(text: $a.avoidFoods)
            PickerCard(title: "Meals a day", options: [2, 3, 4, 5], label: { "\($0)" }, selection: $a.mealsPerDay)
            PickerCard(title: "Cooking", options: CookingStyle.allCases, label: \.label, selection: $a.cooking)
            PickerCard(title: "Food budget", options: Budget.allCases, label: \.label, selection: $a.budget)
            Toggle("Getting enough protein is hard for me", isOn: $a.proteinStruggle).card()
        }
    }

    private var resultStep: some View {
        Group {
            header("You're all set", "Here's where you're starting.")
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Your level").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    Menu {
                        ForEach(ExperienceLevel.allCases) { l in
                            Button(l.label) { a.level = l; a.levelOverridden = true; finish() }
                        }
                    } label: { Label("Change", systemImage: "slider.horizontal.3").font(.subheadline) }
                }
                Text(a.level.label).font(.title2.weight(.bold))
                Text(a.level.detail).font(.subheadline)
                ForEach(a.levelReasons, id: \.self) { r in
                    Label(r, systemImage: "checkmark").font(.footnote).foregroundStyle(.secondary)
                }
                Text("Balance keeps checking your actual workouts and will suggest moving up when you're ready.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .card()
            if let plan = builtPlan {
                VStack(alignment: .leading, spacing: 10) {
                    Text(plan.name).font(.headline)
                    Text(plan.summary).font(.subheadline).foregroundStyle(.secondary)
                    ForEach(plan.days) { day in
                        HStack {
                            Text(day.name).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(day.isActive ? day.focus : "\(day.items.count) exercises").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .card()
            }
        }
    }

    // MARK: Data

    private func load() {
        if let existing = profile.assessment { a = existing }
        else {
            a.goal = profile.weeklyChangeKg < -0.01 ? .loseWeight : profile.weeklyChangeKg > 0.01 ? .buildMuscle : .generalHealth
        }
        if let home = equipmentProfiles.first(where: { $0.place == .home || $0.place == .outdoors }) {
            homeEquipment = Set(home.equipment)
            dumbbellMax = home.dumbbellMaxKg
            homeWeights = home.ownedWeights
        }
        if let gym = equipmentProfiles.first(where: { $0.place == .gym }) { gymEquipment = Set(gym.equipment) }
        gear = CardioGear.load(context)
    }

    private func finish() {
        if !a.levelOverridden { a.level = a.suggestedLevel }
        a.completedAt = Date()
        switch a.goal {
        case .recomposition:
            // A small cut: about half a pound a week.
            let small = -GoalDirection.lose.paces[1]
            if profile.weeklyChangeKg >= -0.01 || profile.weeklyChangeKg < small { profile.weeklyChangeKg = small }
        case .loseWeight: if profile.weeklyChangeKg >= -0.01 { profile.weeklyChangeKg = GoalDirection.lose.defaultChange }
        case .buildMuscle: if profile.weeklyChangeKg <= 0.01 { profile.weeklyChangeKg = GoalDirection.gain.defaultChange }
        case .maintain, .generalHealth, .eatingHabits, .endurance, .strength:
            if profile.weeklyChangeKg > 0.01 && a.goal != .strength { profile.weeklyChangeKg = 0 }
        }
        profile.assessment = a
        saveEquipment()
        builtPlan = Coach.rebuildPlan(profile: profile, context: context)
    }

    private func saveEquipment() {
        func upsert(place: WorkoutPlace, name: String, equipment: Set<String>, active: Bool) {
            let existing = equipmentProfiles.first { $0.place == place || (place == .home && $0.place == .outdoors) }
            let p = existing ?? EquipmentProfile(name: name, place: place.rawValue, equipment: [], isActive: active)
            if existing == nil { context.insert(p) }
            p.equipment = Array(equipment).sorted()
            if place != .gym { p.dumbbellMaxKg = dumbbellMax; p.ownedWeights = homeWeights; p.placeRaw = place.rawValue }
            if active { p.activate(in: context) }
        }
        let outdoorsOnly = !a.places.contains(.home) && a.places.contains(.outdoors)
        if showsHome { upsert(place: outdoorsOnly ? .outdoors : .home, name: outdoorsOnly ? "Outdoors" : "Home", equipment: homeEquipment, active: a.place != .gym) }
        if showsGym { upsert(place: .gym, name: "Gym", equipment: gymEquipment, active: a.place == .gym) }
        var g = gear
        g.answered = true
        CardioGear.save(g, context)
    }
}

// MARK: - Building blocks

extension Set {
    mutating func toggle(_ e: Element) {
        if contains(e) { remove(e) } else { insert(e) }
    }
}

/// A goal she can pick, with a star to make it her main goal.
struct GoalRow: View {
    var goal: PrimaryGoal
    var selected: Bool
    var isMain: Bool
    var blocked: Bool
    var action: () -> Void
    var star: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button { Haptics.tap(); action() } label: {
                HStack(spacing: 14) {
                    Image(systemName: goal.symbol)
                        .font(.headline)
                        .foregroundStyle(selected ? Color.white : Color.brand)
                        .frame(width: 40, height: 40)
                        .background(selected ? Color.brand : Color.brand.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(goal.label).font(.headline).foregroundStyle(.primary)
                        if isMain { Text("Main goal").font(.caption.weight(.semibold)).foregroundStyle(Color.brand) }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(blocked)
            if selected {
                Button { Haptics.tap(); star() } label: {
                    Image(systemName: isMain ? "star.fill" : "star")
                        .font(.title3)
                        .foregroundStyle(isMain ? Color.orange : Color.secondary)
                        .frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isMain ? "Main goal" : "Make \(goal.label) your main goal")
            }
        }
        .card(padding: 12)
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
            .strokeBorder(selected ? Color.brand : .clear, lineWidth: 2))
        .opacity(blocked ? 0.4 : 1)
    }
}

struct ChoiceRow: View {
    var title: String
    var symbol: String
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button { Haptics.tap(); action() } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.headline)
                    .foregroundStyle(selected ? Color.white : Color.brand)
                    .frame(width: 40, height: 40)
                    .background(selected ? Color.brand : Color.brand.opacity(0.12), in: Circle())
                Text(title).font(.headline).foregroundStyle(.primary)
                Spacer()
                if selected { Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(Color.brand) }
            }
            .card(padding: 12)
            .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
                .strokeBorder(selected ? Color.brand : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

struct YesNoRow: View {
    var title: String
    @Binding var value: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.medium))
            HStack(spacing: 8) {
                choice("Yes", true)
                choice("No", false)
            }
        }
        .card(padding: 14)
    }

    private func choice(_ label: String, _ v: Bool) -> some View {
        Button { Haptics.tap(); value = v } label: {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 38)
                .foregroundStyle(value == v ? Color.white : Color.primary)
                .background(value == v ? Color.brand : Color.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

struct PickerCard<T: Hashable>: View {
    var title: String
    var options: [T]
    var label: (T) -> String
    @Binding var selection: T

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.subheadline.weight(.medium))
            FlowLayout(spacing: 8) {
                ForEach(options, id: \.self) { o in
                    Button { Haptics.tap(); selection = o } label: {
                        Text(label(o))
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .foregroundStyle(selection == o ? Color.white : Color.primary)
                            .background(selection == o ? Color.brand : Color.cardRaised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .card(padding: 14)
    }
}

/// Foods to avoid, entered one at a time and shown as removable chips.
/// Stored as a comma-separated list so older answers keep working.
struct AvoidFoodsField: View {
    @Binding var text: String
    @State private var entry = ""
    @FocusState private var focused: Bool

    private var foods: [String] {
        text.split(whereSeparator: { $0 == "," || $0 == "\n" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Add a food", text: $entry)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .onChange(of: entry) { _, new in
                        if new.contains(",") { add() }
                    }
                Button("Add", action: add)
                    .fontWeight(.semibold)
                    .disabled(entry.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if !foods.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(foods, id: \.self) { food in
                        Button { remove(food) } label: {
                            HStack(spacing: 4) {
                                Text(food)
                                Image(systemName: "xmark").font(.caption2.weight(.bold))
                            }
                            .font(.subheadline.weight(.medium))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 34)
                            .foregroundStyle(Color.white)
                            .background(Color.brand, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(food)")
                    }
                }
            }
        }
        .card()
    }

    private func add() {
        let parts = entry.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        entry = ""
        guard !parts.isEmpty else { return }
        var list = foods
        for p in parts where !list.contains(where: { $0.caseInsensitiveCompare(p) == .orderedSame }) { list.append(p) }
        text = list.joined(separator: ", ")
        Haptics.tap()
        focused = true
    }

    private func remove(_ food: String) {
        text = foods.filter { $0 != food }.joined(separator: ", ")
        Haptics.tap()
    }
}

struct ChipGrid<T: Hashable>: View {
    var items: [T]
    var label: (T) -> String
    var selected: Set<T>
    var toggle: (T) -> Void

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { item in
                let on = selected.contains(item)
                Button { Haptics.tap(); toggle(item) } label: {
                    HStack(spacing: 4) {
                        if on { Image(systemName: "checkmark").font(.caption.weight(.bold)) }
                        Text(label(item))
                    }
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .foregroundStyle(on ? Color.white : Color.primary)
                    .background(on ? Color.brand : Color.card, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

struct StepperCard: View {
    var title: String
    @Binding var value: Int
    var range: ClosedRange<Int>
    var unit: String

    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.medium))
            Spacer()
            Button { value = max(range.lowerBound, value - 1) } label: { Image(systemName: "minus").frame(width: 30, height: 30) }
                .buttonStyle(.bordered).buttonBorderShape(.circle)
            Text("\(value)").font(.number(18)).frame(minWidth: 28)
            Button { value = min(range.upperBound, value + 1) } label: { Image(systemName: "plus").frame(width: 30, height: 30) }
                .buttonStyle(.bordered).buttonBorderShape(.circle)
        }
        .card(padding: 14)
    }
}

struct EquipmentPicker: View {
    @Binding var selection: Set<String>
    var groups: [EquipmentKind.Group] = EquipmentKind.Group.allCases

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(groups, id: \.self) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(group.rawValue).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    ChipGrid(items: EquipmentKind.allCases.filter { $0.group == group }.map(\.rawValue),
                             label: { EquipmentKind(rawValue: $0)?.label ?? $0 },
                             selected: selection) { selection.toggle($0) }
                }
            }
        }
    }
}

/// Wraps children onto new lines, like words in a paragraph.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0 && x + s.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += s.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, s.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX && x + s.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowHeight = max(rowHeight, s.height)
        }
    }
}
