import SwiftData
import SwiftUI

/// Loads the plan document and refreshes when it changes.
struct PlanReader<Content: View>: View {
    @Query(filter: #Predicate<StoredDoc> { $0.key == "plan" }) private var docs: [StoredDoc]
    @ViewBuilder var content: (TrainingPlan?) -> Content

    var body: some View {
        content(docs.first.flatMap { try? JSONDecoder().decode(TrainingPlan.self, from: $0.data) }?.friendly())
    }
}

/// Train tab card: her plan and the next session.
struct ProgramCard: View {
    let plan: TrainingPlan
    @Bindable var profile: UserProfile
    var open: (PlanDay) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your plan").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(plan.name).font(.headline)
                }
                Spacer()
                PlaceSwitcher(profile: profile)
            }
            if let day = plan.nextDay {
                Button { open(day) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: day.isActive ? "figure.walk" : "figure.strengthtraining.traditional")
                            .font(.title3).foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(Color.brand, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Up next: \(day.name)").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(day.isActive ? day.focus : "\(day.focus) · \(day.items.count) exercises").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(plan.days.enumerated()), id: \.element.id) { i, day in
                        Button { open(day) } label: {
                            Text(day.name)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .foregroundStyle(i == plan.nextDayIndex % max(1, plan.days.count) ? Color.white : Color.primary)
                                .background(i == plan.nextDayIndex % max(1, plan.days.count) ? Color.brand : Color.cardRaised, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .card()
    }
}

/// Preview of a planned session: warm-up, exercises with the why, cool-down, start.
struct PlanDayView: View {
    let initialDay: PlanDay
    @Bindable var profile: UserProfile
    @State private var reloaded: PlanDay?
    @State private var short = false
    private var day: PlanDay { reloaded ?? initialDay }

    init(day: PlanDay, profile: UserProfile) {
        self.initialDay = day
        self.profile = profile
    }

    /// The 20-minute version: the first four exercises, two sets each.
    private var shown: PlanDay {
        guard short else { return day }
        var d = day
        d.items = Array(d.items.prefix(4)).map { var i = $0; i.sets = min(i.sets, 2); return i }
        return d
    }
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(WorkoutPresenter.self) private var presenter
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @State private var expanded: String?
    @State private var session: FlexibilityView.SessionLaunch?
    @State private var guide: ExerciseInfo?
    @State private var showBusy = false

    var body: some View {
        let input = Coach.input(profile: profile, context: context)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(day.name).font(.title.weight(.bold))
                    if !day.name.contains(day.focus) {
                        Text(day.focus).font(.headline).foregroundStyle(Color.brand)
                    }
                    Text(day.why).font(.subheadline).foregroundStyle(.secondary)
                    let gear = gearNeeded(input)
                    if !gear.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(gear, id: \.self) { g in
                                Text(g).font(.caption.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5)
                                    .background(Color.card, in: Capsule())
                            }
                        }
                    }
                }
                if !day.isActive && day.items.count > 4 {
                    Picker("Length", selection: $short) {
                        Text("Full").tag(false)
                        Text("Short · about 20 min").tag(true)
                    }
                    .pickerStyle(.segmented)
                }

                let warm = ProgramEngine.warmUp(for: day, input: input)
                if !warm.isEmpty {
                    sessionRow(title: "Warm up first", subtitle: "\(minutes(warm)) min · gets your joints and muscles ready", symbol: "flame") {
                        session = .init(title: "Warm-up", steps: GuidedStep.steps(for: warm))
                    }
                }

                ForEach(shown.items) { item in itemCard(item, input: input) }

                let cool = ProgramEngine.coolDown(for: day, input: input)
                sessionRow(title: "Cool down after", subtitle: "\(minutes(cool)) min of gentle stretches", symbol: "wind") {
                    session = .init(title: "Cool-down", steps: GuidedStep.steps(for: cool))
                }
                if day.isActive {
                    NavigationLink { FlexibilityView(profile: profile) } label: {
                        Label("Choose a stretch or yoga session", systemImage: "figure.yoga").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                }
            }
            .padding(Metrics.gutter)
            .padding(.bottom, 90)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            if !day.items.isEmpty {
                Button("Start \(day.name)") { start() }
                    .buttonStyle(.primary)
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 8)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(item: $session) { s in GuidedSessionView(title: s.title, steps: s.steps) }
        .sheet(item: $guide) { e in
            NavigationStack { ExerciseDetailView(exercise: e, metric: profile.usesMetric, showsHistory: true) }
        }
        .alert("A workout is already running", isPresented: $showBusy) {
            Button("Open it") { presenter.isPresented = true }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Equipment this workout uses, from what she has.
    private func gearNeeded(_ input: CoachInput) -> [String] {
        let have = input.equipment
        var out: [String] = []
        for item in shown.items {
            guard let c = CoachLibrary.shared.exercise(item.exerciseID),
                  let group = c.equip.first(where: { g in g.allSatisfy { have.contains($0) || $0.isEmpty } }) else { continue }
            for raw in group { if let label = EquipmentKind(rawValue: raw)?.label, !out.contains(label) { out.append(label) } }
        }
        return out
    }

    private func minutes(_ moves: [FlexMove]) -> Int {
        max(1, GuidedStep.steps(for: moves).reduce(0) { $0 + $1.seconds } / 60)
    }

    private func sessionRow(title: String, subtitle: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Color.brand)
                    .frame(width: 40, height: 40).background(Color.brand.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.brand)
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
    }

    private func itemCard(_ item: PlanItem, input: CoachInput) -> some View {
        let info = ExerciseLibrary.shared.exercise(item.exerciseID)
        let coachEx = CoachLibrary.shared.exercise(item.exerciseID)
        let isOpen = expanded == item.id
        return VStack(alignment: .leading, spacing: 10) {
            Button { withAnimation(.snappy) { expanded = isOpen ? nil : item.id } } label: {
                HStack(spacing: 12) {
                    ExerciseThumb(exercise: info, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(info?.name ?? item.exerciseID).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text(prescription(item, coachEx: coachEx, metric: input.metric)).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: isOpen ? "chevron.up" : "questionmark.circle").foregroundStyle(Color.brand)
                }
            }
            .buttonStyle(.plain)
            if isOpen {
                if let change = item.lastChange {
                    Label(change, systemImage: "arrow.up.right").font(.footnote).foregroundStyle(Color.positive)
                }
                Text("Why this").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(item.why).font(.subheadline)
                Text("Choosing your weight").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(item.weightTip).font(.subheadline)
                HStack(spacing: 8) {
                    if let info {
                        Button("How to do it") { guide = info }.buttonStyle(.soft)
                    }
                    if let c = coachEx {
                        let swaps = Array(ProgramEngine.ranked(c.pattern, input: input, excluding: Set(day.items.map(\.exerciseID))).prefix(5))
                        if !swaps.isEmpty {
                            Menu {
                                ForEach(swaps) { alt in
                                    Button(ExerciseLibrary.shared.exercise(alt.id)?.name ?? alt.id) {
                                        Coach.swap(dayID: day.id, itemID: item.id, to: alt.id, profile: profile, context: context)
                                        reloaded = Coach.plan(in: context)?.days.first { $0.id == day.id }
                                        Haptics.success()
                                    }
                                }
                            } label: {
                                Label("Swap", systemImage: "arrow.triangle.swap").font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14).frame(minHeight: 44)
                                    .background(Color.brand.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                }
            }
        }
        .card(padding: 14)
    }
}

func prescription(_ item: PlanItem, coachEx: CoachExercise?, metric: Bool) -> String {
    if item.pattern == .conditioning { return "\(item.repLow)–\(item.repHigh) minutes, easy to moderate pace" }
    let unit = coachEx?.isTimed == true ? "sec" : "reps"
    var text = "\(item.sets) × \(item.repLow)–\(item.repHigh) \(unit)"
    if item.weightKg > 0 {
        text += " · \(Units.weight(item.weightKg, metric: metric, decimals: 0))\(coachEx?.load.perHand == true ? " each" : "")"
    }
    if item.rest > 0 { text += " · rest \(TimeInterval(item.rest).clock)" }
    return text
}

extension PlanDayView {
    private func start() {
        guard active.isEmpty else { showBusy = true; return }
        Coach.startWorkout(day: shown, in: context)
        Haptics.success()
        dismiss()
        presenter.isPresented = true
    }
}

/// Coaching sections shown on an exercise: setup, breathing, mistakes, safety, progressions, swaps.
struct ExerciseCoachSections: View {
    enum Part { case before, after }
    let exercise: ExerciseInfo
    @Bindable var profile: UserProfile
    var part: Part
    @Environment(\.modelContext) private var context

    var body: some View {
        if let c = CoachLibrary.shared.exercise(exercise.id) {
            if part == .before {
                VStack(alignment: .leading, spacing: 12) {
                    Text(c.why).font(.subheadline).card()
                    section("Set up", symbol: "wrench.adjustable", text: [c.setup, c.adjust].filter { !$0.isEmpty }.joined(separator: " "))
                    section("Starting position", symbol: "figure.stand", text: c.position)
                }
            } else {
                after(c)
            }
        }
    }

    private func after(_ c: CoachExercise) -> some View {
        let input = Coach.input(profile: profile, context: context)
        return VStack(alignment: .leading, spacing: 12) {
                section("Breathing", symbol: "wind", text: c.breathing)
                if !c.mistakes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Common mistakes", systemImage: "exclamationmark.triangle").font(.headline)
                        ForEach(c.mistakes, id: \.self) { m in
                            Label(m, systemImage: "xmark").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .card()
                }
                section("Stay safe", symbol: "shield", text: c.safety)
                easierHarder(c)
                let p = ProgramEngine.prescription(c, input: input)
                let start = ProgramEngine.startingWeight(c, input: input)
                VStack(alignment: .leading, spacing: 6) {
                    Label("For you", systemImage: "person").font(.headline)
                    Text(c.load == .cardio ? "\(p.low)–\(p.high) minutes" :
                            "\(p.sets) sets of \(p.low)–\(p.high) \(c.isTimed ? "seconds" : "reps"), resting \(TimeInterval(p.rest).clock)")
                        .font(.subheadline.weight(.semibold))
                    Text(ProgramEngine.weightTip(c, input: input, weightKg: start)).font(.subheadline).foregroundStyle(.secondary)
                }
                .card()
                let swaps = ProgramEngine.ranked(c.pattern, input: input, excluding: [c.id]).prefix(3)
                if !swaps.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("If it's busy or doesn't feel right", systemImage: "arrow.triangle.swap").font(.headline)
                        ForEach(Array(swaps)) { s in
                            HStack(spacing: 10) {
                                ExerciseThumb(exercise: ExerciseLibrary.shared.exercise(s.id), size: 36)
                                Text(ExerciseLibrary.shared.exercise(s.id)?.name ?? s.id).font(.subheadline)
                            }
                        }
                    }
                    .card()
                }
            }
    }

    @ViewBuilder
    private func easierHarder(_ c: CoachExercise) -> some View {
        let harderName = c.next.flatMap { ExerciseLibrary.shared.exercise($0)?.name }
        if !c.easier.isEmpty || !c.progress.isEmpty || harderName != nil {
            VStack(alignment: .leading, spacing: 10) {
                Label("Easier · Harder", systemImage: "arrow.up.arrow.down").font(.headline)
                if !c.easier.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("EASIER").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        Text(c.easier).font(.subheadline)
                    }
                }
                if harderName != nil || !c.progress.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("HARDER").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        if let harderName { Text("Next step: \(harderName)").font(.subheadline.weight(.semibold)) }
                        if !c.progress.isEmpty { Text(c.progress).font(.subheadline) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }

    @ViewBuilder
    private func section(_ title: String, symbol: String, text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Label(title, systemImage: symbol).font(.headline)
                Text(text).font(.subheadline)
            }
            .card()
        }
    }
}
