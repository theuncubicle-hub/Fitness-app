import HealthKit
import SwiftData
import SwiftUI

// MARK: - Plain names for plan days

extension TrainingPlan {
    /// "Workout 1", "Workout 2"… instead of Day A/B/C, so anyone can tell what's next.
    func friendly() -> TrainingPlan {
        var p = self
        var n = 0
        for i in p.days.indices {
            if p.days[i].isActive {
                if p.days[i].name == "Active day" { p.days[i].name = "Cardio and stretch day" }
            } else {
                n += 1
                if p.days[i].focus == "Full body" { p.days[i].focus = "Whole body" }
                // "Workout 2 · Arms and back": the number plus what it works.
                if !p.days[i].name.hasPrefix("Workout ") { p.days[i].name = "Workout \(n) · \(p.days[i].focus)" }
            }
        }
        return p
    }

    /// Strength days only, for "Workout 1 of 3 this week".
    var strengthDays: Int { days.filter { !$0.isActive }.count }
}

extension PlanDay {
    /// The first few exercise names, for a plain-language preview.
    var preview: String {
        let names = items.prefix(3).compactMap { ExerciseLibrary.shared.exercise($0.exerciseID)?.name }
        let more = items.count - names.count
        return names.joined(separator: ", ") + (more > 0 ? " and \(more) more" : "")
    }
}

// MARK: - This week's plan

struct WeekPlanCard: View {
    let plan: TrainingPlan
    @Bindable var profile: UserProfile
    var open: (PlanDay) -> Void
    var addExtra: () -> Void
    var startRoutine: (Routine, String?) -> Void = { _, _ in }
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var finished: [Workout]
    @Query private var routines: [Routine]
    /// Watches this week's extras and swaps so the card updates when they change.
    @AppStorage("weekAdditions") private var additionsData = Data()

    private func routine(_ id: UUID?) -> Routine? { id.flatMap { rid in routines.first { $0.id == rid } } }

    private var weekStart: Date {
        Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date().startOfDay
    }
    private var thisWeek: [Workout] { finished.filter { $0.startedAt >= weekStart } }
    private var planDone: Int { thisWeek.filter { !$0.planDayID.isEmpty }.count }
    private var extras: Int { thisWeek.filter { $0.planDayID.isEmpty }.count }

    var body: some View {
        let _ = additionsData
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("YOUR PLAN · \(plan.daysPerWeek) WORKOUTS A WEEK").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                Spacer()
                PlaceSwitcher(profile: profile)
            }
            weekStrip
            Text(progressLine).font(.subheadline.weight(.semibold))

            if let day = plan.nextDay, let swap = routine(WeekAdditions.replacement(for: day.id)) {
                Divider()
                VStack(alignment: .leading, spacing: 3) {
                    Text("UP NEXT · SWAPPED THIS WEEK").font(.caption.weight(.bold)).foregroundStyle(Color.brand)
                    Text(swap.name).font(.title3.weight(.bold))
                    Text("Replaces \(day.name) this week · \(swap.items.count) moves").font(.subheadline).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button { startRoutine(swap, day.id) } label: { Text("Start \(swap.name)").frame(maxWidth: .infinity) }
                        .buttonStyle(.primary)
                    Button("Undo") { WeekAdditions.remove(routineID: swap.id) }.buttonStyle(.soft)
                }
            } else if let day = plan.nextDay {
                Divider()
                Button { open(day) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("UP NEXT").font(.caption.weight(.bold)).foregroundStyle(Color.brand)
                        Text(day.isActive || day.name.contains(day.focus) ? day.name : "\(day.name): \(day.focus)").font(.title3.weight(.bold)).foregroundStyle(.primary)
                        Text(day.isActive ? day.focus : "\(day.preview) · about \(plan.sessionMinutes) min")
                            .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                HStack(spacing: 8) {
                    Button { open(day) } label: { Text("See workout").frame(maxWidth: .infinity) }
                        .buttonStyle(.primary)
                    Menu {
                        ForEach(plan.days) { d in
                            Button("\(d.name): \(d.isActive ? d.focus : d.focus)") { open(d) }
                        }
                    } label: {
                        Text("All workouts").font(.headline).padding(.horizontal, 14).frame(minHeight: 54)
                            .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
            ForEach(WeekAdditions.extras.compactMap { routine($0) }) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("EXTRA THIS WEEK").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        Text(r.name).font(.subheadline.weight(.semibold))
                    }
                    Spacer()
                    Button("Start") { startRoutine(r, nil) }.buttonStyle(.soft)
                }
            }
            Button(action: addExtra) {
                Label("Add an extra workout this week", systemImage: "plus.circle")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .card()
    }

    private var progressLine: String {
        let goal = plan.daysPerWeek
        var line = planDone >= goal ? "All \(goal) done this week. Nice work!" : "\(planDone) of \(goal) done this week"
        if extras > 0 { line += " · +\(extras) extra" }
        return line
    }

    /// Monday–Sunday with a check on days she finished any workout.
    private var weekStrip: some View {
        let cal = Calendar.current
        return HStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let date = cal.date(byAdding: .day, value: i, to: weekStart) ?? Date()
                let done = thisWeek.contains { cal.isDate($0.startedAt, inSameDayAs: date) }
                let today = cal.isDateInToday(date)
                VStack(spacing: 4) {
                    Text(date.formatted(.dateTime.weekday(.narrow))).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    ZStack {
                        Circle().fill(done ? Color.brand : Color.cardRaised)
                        if done {
                            Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white)
                        }
                        if today && !done { Circle().strokeBorder(Color.brand, lineWidth: 2) }
                    }
                    .frame(width: 30, height: 30)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(date.formatted(.dateTime.weekday(.wide)))\(done ? ", worked out" : "")")
            }
        }
    }
}

// MARK: - Extra workouts

struct ExtraWorkoutSheet: View {
    let plan: TrainingPlan?
    var repeatDay: (PlanDay) -> Void
    var cardio: (ActivityKind) -> Void
    var stretch: () -> Void
    var ownWorkout: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let plan {
                    Section {
                        ForEach(plan.days.filter { !$0.isActive }) { d in
                            Button { dismiss(); repeatDay(d) } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Repeat \(d.name): \(d.focus)").foregroundStyle(.primary)
                                    Text(d.preview).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    } header: {
                        Text("Do a plan workout again")
                    } footer: {
                        Text("Extra workouts don't change your plan's order. Your next planned workout stays the same.")
                    }
                }
                Section("Something different") {
                    Button { dismiss(); cardio(.walk) } label: { Label("A walk", systemImage: "figure.walk") }
                    Button { dismiss(); cardio(.run) } label: { Label("A run", systemImage: "figure.run") }
                    Button { dismiss(); cardio(.bike) } label: { Label("A bike ride", systemImage: "figure.outdoor.cycle") }
                    Button { dismiss(); cardio(.hiit) } label: { Label("HIIT", systemImage: "bolt.heart") }
                    Button { dismiss(); stretch() } label: { Label("Stretch and yoga", systemImage: "figure.yoga") }
                    Button { dismiss(); ownWorkout() } label: { Label("Build my own strength workout", systemImage: "dumbbell") }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Extra workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

// MARK: - Activity grid

enum ActivityKind: String, Identifiable, CaseIterable {
    case strength, walk, run, bike, stretch, hiit, swim, more
    var id: String { rawValue }
    var label: String {
        switch self {
        case .strength: return "Strength"
        case .walk: return "Walk"
        case .run: return "Run"
        case .bike: return "Bike"
        case .stretch: return "Stretch and yoga"
        case .hiit: return "HIIT"
        case .swim: return "Swim"
        case .more: return "More"
        }
    }
    var symbol: String {
        switch self {
        case .strength: return "dumbbell.fill"
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .bike: return "figure.outdoor.cycle"
        case .stretch: return "figure.yoga"
        case .hiit: return "bolt.heart.fill"
        case .swim: return "figure.pool.swim"
        case .more: return "ellipsis"
        }
    }
}

struct ActivityGrid: View {
    var pick: (ActivityKind) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(ActivityKind.allCases) { k in
                Button { Haptics.tap(); pick(k) } label: {
                    VStack(spacing: 6) {
                        Image(systemName: k.symbol)
                            .font(.title3)
                            .foregroundStyle(Color.brand)
                            .frame(width: 42, height: 42)
                            .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text(k.label).font(.caption.weight(.semibold)).foregroundStyle(.primary)
                            .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, minHeight: 92)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Cardio setup (then the Ready screen, where she taps Start)

struct CardioOption: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let type: HKWorkoutActivityType
    let indoor: Bool
    let steps: Bool
    let met: Double

    static func options(for kind: ActivityKind) -> [CardioOption] {
        switch kind {
        case .run: return [
            .init(id: "run-out", name: "Outdoor run", symbol: "figure.run", type: .running, indoor: false, steps: true, met: 9.0),
            .init(id: "run-tread", name: "Treadmill run", symbol: "figure.run", type: .running, indoor: true, steps: true, met: 9.0),
            .init(id: "run-trail", name: "Trail run", symbol: "figure.hiking", type: .running, indoor: false, steps: true, met: 9.5),
        ]
        case .bike: return [
            .init(id: "bike-out", name: "Outdoor ride", symbol: "figure.outdoor.cycle", type: .cycling, indoor: false, steps: false, met: 7.5),
            .init(id: "bike-in", name: "Indoor bike", symbol: "figure.indoor.cycle", type: .cycling, indoor: true, steps: false, met: 7.0),
        ]
        case .swim: return [
            .init(id: "swim-pool", name: "Pool swim", symbol: "figure.pool.swim", type: .swimming, indoor: true, steps: false, met: 7.0),
            .init(id: "swim-open", name: "Open water swim", symbol: "figure.open.water.swim", type: .swimming, indoor: false, steps: false, met: 8.0),
        ]
        case .hiit: return [
            .init(id: "hiit", name: "HIIT", symbol: "bolt.heart.fill", type: .highIntensityIntervalTraining, indoor: true, steps: false, met: 8.0),
            .init(id: "kickbox", name: "Kickboxing", symbol: "figure.kickboxing", type: .kickboxing, indoor: true, steps: false, met: 7.5),
            .init(id: "dance", name: "Cardio dance", symbol: "figure.dance", type: .cardioDance, indoor: true, steps: true, met: 6.0),
        ]
        case .more:
            return ActivityCatalog.added.filter { !["act-outdoor-walk", "act-outdoor-run", "act-pool-swim", "act-open-water-swim", "act-hiit", "act-yoga"].contains($0.id) }
                .map { a -> CardioOption in
                    CardioOption(id: a.id, name: a.name, symbol: ActivityCatalog.symbol(for: ExerciseInfo(id: a.id, name: a.name, category: a.kind, equipment: a.equipment,
                                                                                                    level: "beginner", primary: [], secondary: [], steps: [], frames: 0)) ?? "figure.mixed.cardio",
                          type: a.type, indoor: a.indoor, steps: a.tracksDistance && a.kind == "cardio", met: a.kind == "sports" ? 6.0 : a.kind == "stretching" ? 3.0 : 6.0)
                }
        default: return []
        }
    }
}

struct CardioSetupView: View {
    let kind: ActivityKind
    var launch: (WalkProgram) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var option: CardioOption?
    @State private var minutes: Int? = 30

    private let goals: [Int?] = [nil, 15, 20, 30, 45, 60]

    var body: some View {
        NavigationStack {
            List {
                Section(kind == .more ? "Pick an activity" : "Type") {
                    ForEach(CardioOption.options(for: kind)) { o in
                        Button { option = o; Haptics.tap() } label: {
                            HStack(spacing: 12) {
                                Image(systemName: o.symbol).foregroundStyle(Color.brand).frame(width: 28)
                                Text(o.name).foregroundStyle(.primary)
                                Spacer()
                                if option?.id == o.id { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.brand) }
                            }
                        }
                    }
                }
                Section("Goal") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(goals, id: \.self) { g in
                                Button { minutes = g } label: {
                                    Text(g.map { "\($0) min" } ?? "No time limit")
                                        .font(.subheadline.weight(.semibold))
                                        .padding(.horizontal, 14).frame(minHeight: 40)
                                        .foregroundStyle(minutes == g ? Color.white : Color.primary)
                                        .background(minutes == g ? Color.brand : Color.cardRaised, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(kind.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Next") {
                        guard let o = option else { return }
                        let p = WalkPrograms.activity(name: o.name, symbol: o.symbol, type: o.type, indoor: o.indoor,
                                                      tracksSteps: o.steps, met: o.met, minutes: minutes)
                        dismiss()
                        launch(p)
                    }
                    .fontWeight(.semibold)
                    .disabled(option == nil)
                }
            }
            .onAppear { if option == nil, kind != .more { option = CardioOption.options(for: kind).first } }
        }
    }
}
