import SwiftData
import SwiftUI

struct TrainView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(WorkoutPresenter.self) private var presenter
    @Query(sort: \Routine.createdAt) private var routines: [Routine]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse)
    private var history: [Workout]
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }) private var active: [Workout]
    @Query private var customExercises: [CustomExercise]

    @State private var editingRoutine: Routine?
    @State private var showActiveAlert = false
    @State private var planDay: PlanDay?
    @State private var showAssessment = false
    @State private var cardioKind: ActivityKind?
    @State private var cardioLaunch: WalkProgram?
    @State private var showStrengthPicker = false
    @State private var showExtra = false
    @State private var showWalks = false
    @State private var showStretch = false
    @State private var addOn: AddOnWorkout?
    @State private var guided: GuidedLaunchItem?
    @State private var missedTick = 0
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var memories: [CoachMemory]

    struct GuidedLaunchItem: Identifiable {
        let id = UUID()
        let title: String
        let steps: [GuidedStep]
    }

    /// Core-safe add-ons when she's postpartum or told her coach she's healing her core.
    private var coreSafe: Bool {
        if profile.assessment?.pregnantOrPostpartum == true { return true }
        let words = ["diastasis", "pelvic floor", "postpartum", "c-section", "twins", "baby", "core healing", "healing my core"]
        return memories.contains { m in words.contains { m.text.lowercased().contains($0) } }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PlanReader { plan in
                        if let plan {
                            if let missed = MissedDay.missed(plan: plan, finished: history), missedTick >= 0 {
                                MissedDayCard(day: missed, due: MissedDay.dueDate(plan: plan, finished: history),
                                              doToday: { MissedDay.dismissToday(); missedTick += 1; planDay = missed },
                                              doShort: { startPlanDay(MissedDay.shortened(missed)) },
                                              skip: { merge in MissedDay.skip(missed, merge: merge, context: context); missedTick += 1 })
                            }
                            NavigationLink { ProgramPhaseView(profile: profile) } label: {
                                let pos = ProgramPhase.position(plan: plan)
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text("YOUR PROGRAM").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                                        Text(pos.label).font(.subheadline.weight(.semibold))
                                        HStack(spacing: 3) {
                                            ForEach(0..<pos.phase.length, id: \.self) { i in
                                                Capsule().fill(i < pos.week ? Color.brand : Color.secondary.opacity(0.2)).frame(height: 6)
                                            }
                                        }
                                    }
                                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                }
                                .card(padding: 16)
                            }
                            .buttonStyle(.plain)
                            WeekPlanCard(plan: plan, profile: profile, open: { planDay = $0 }, addExtra: { showExtra = true },
                                         startRoutine: { r, dayID in start(r, planDayID: dayID) })
                                .sheet(isPresented: $showExtra) {
                                    ExtraWorkoutSheet(plan: plan, repeatDay: { planDay = $0 }, cardio: { pick($0) },
                                                      stretch: { showStretch = true }, ownWorkout: { pick(.strength) })
                                }
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Get a plan made for you").font(.headline)
                                Text("Answer a few questions and Balance builds workouts for your level, goal and equipment, with starting weights.")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                Button("Build my plan") { showAssessment = true }.buttonStyle(.soft)
                            }
                            .card()
                        }
                    }

                    SectionTitle(title: "Featured add-ons")
                    AddOnGrid(coreSafe: coreSafe) { addOn = $0 }

                    SectionTitle(title: "Start an activity")
                    ActivityGrid { pick($0) }
                    Text("Each one opens a Ready screen. Nothing starts until you tap Start.")
                        .font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity)

                    WalkingCard(profile: profile)

                    SectionTitle(title: "My workouts", trailing: "New") { newRoutine() }

                    if routines.isEmpty {
                        EmptyStateView(symbol: "list.bullet.rectangle", title: "No saved workouts yet",
                                       message: "Save the workouts you repeat, or ask your coach to build one, and start them with one tap.")
                            .card()
                    }
                    ForEach(routines) { routine in
                        RoutineCard(routine: routine, custom: customExercises,
                                    start: { start(routine) },
                                    edit: { editingRoutine = routine },
                                    duplicate: { duplicate(routine) },
                                    delete: { context.delete(routine) })
                    }

                    NavigationLink {
                        ExerciseLibraryView(profile: profile)
                    } label: {
                        HStack {
                            Label("Exercise library", systemImage: "books.vertical")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .card(padding: 16)
                    }
                    .buttonStyle(.plain)

                    NavigationLink { WorkoutHistoryView(profile: profile) } label: {
                        HStack {
                            Label("History and records", systemImage: "clock.arrow.circlepath").font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("Strength · Cardio").font(.caption).foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .card(padding: 16)
                    }
                    .buttonStyle(.plain)
                    if !history.isEmpty {
                        SectionTitle(title: "Recent")
                        ForEach(history.prefix(3)) { workout in
                            NavigationLink { WorkoutDetailView(workout: workout, profile: profile) } label: {
                                WorkoutSummaryRow(workout: workout, metric: profile.usesMetric)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle("Workout")
            .sheet(item: $addOn) { a in
                AddOnPreview(addOn: a, startStrength: { items in startAddOn(a, items) }, startGuided: { moves in
                    Task { try? await Task.sleep(for: .milliseconds(400)); guided = GuidedLaunchItem(title: a.title, steps: GuidedStep.steps(for: moves)) }
                })
            }
            .fullScreenCover(item: $guided) { g in GuidedSessionView(title: g.title, steps: g.steps) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { AskCoachButton(profile: profile) } }
            .navigationDestination(isPresented: $showWalks) { WalkHubView(profile: profile) }
            .navigationDestination(isPresented: $showStretch) { FlexibilityView(profile: profile) }
            .sheet(item: $cardioKind) { kind in
                CardioSetupView(kind: kind) { p in
                    Task { try? await Task.sleep(for: .milliseconds(350)); cardioLaunch = p }
                }
            }
            .fullScreenCover(item: $cardioLaunch) { p in
                let data = Walking.load(context)
                WalkSessionView(model: WalkSessionModel(program: p, metric: profile.usesMetric,
                                                        bodyWeightKg: weights.first?.kg ?? profile.startWeightKg, firstName: profile.name,
                                                        stepsToday: Walking.steps(on: Date(), data), stepGoal: data.stepGoal))
            }
            .sheet(isPresented: $showStrengthPicker) {
                ExercisePickerView { ids in
                    guard !ids.isEmpty, active.isEmpty else { return }
                    let workout = WorkoutActions.start(routine: nil, in: context)
                    for id in ids { WorkoutActions.add(exerciseID: id, to: workout, in: context) }
                    Task { try? await Task.sleep(for: .milliseconds(400)); presenter.isPresented = true }
                }
            }
            .sheet(item: $editingRoutine) { routine in
                RoutineEditorView(routine: routine, profile: profile)
            }
            .navigationDestination(item: $planDay) { day in PlanDayView(day: day, profile: profile) }
            .fullScreenCover(isPresented: $showAssessment) { AssessmentFlow(profile: profile) }
            .alert("A workout is already running", isPresented: $showActiveAlert) {
                Button("Open it") { presenter.isPresented = true }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Finish or discard it before starting another.")
            }
        }
    }

    /// What each activity tile opens. Nothing starts on its own.
    private func pick(_ kind: ActivityKind) {
        switch kind {
        case .strength:
            guard active.isEmpty else { showActiveAlert = true; return }
            showStrengthPicker = true
        case .walk: showWalks = true
        case .stretch: showStretch = true
        default: cardioKind = kind
        }
    }

    private func start(_ routine: Routine?, planDayID: String? = nil) {
        guard active.isEmpty else { showActiveAlert = true; return }
        let workout = WorkoutActions.start(routine: routine, in: context)
        if let planDayID { workout.planDayID = planDayID }
        Haptics.success()
        presenter.isPresented = true
    }

    private func startPlanDay(_ day: PlanDay) {
        guard active.isEmpty else { showActiveAlert = true; return }
        MissedDay.dismissToday()
        missedTick += 1
        Coach.startWorkout(day: day, in: context)
        Haptics.success()
        presenter.isPresented = true
    }

    private func startAddOn(_ a: AddOnWorkout, _ items: [AddOnWorkout.Item]) {
        guard active.isEmpty else { showActiveAlert = true; return }
        let workout = WorkoutActions.start(routine: nil, in: context)
        workout.name = a.title
        for i in items { WorkoutActions.add(exerciseID: i.exerciseID, to: workout, sets: i.sets, reps: i.reps, rest: 45, in: context) }
        Task { try? await Task.sleep(for: .milliseconds(400)); presenter.isPresented = true }
    }

    private func newRoutine() {
        let routine = Routine(name: "")
        context.insert(routine)
        editingRoutine = routine
    }

    private func duplicate(_ routine: Routine) {
        let copy = Routine(name: routine.name + " copy")
        context.insert(copy)
        for item in routine.orderedItems {
            let new = RoutineExercise(exerciseID: item.exerciseID, order: item.order, setCount: item.setCount,
                                      targetReps: item.targetReps, restSeconds: item.restSeconds)
            context.insert(new)
            new.routine = copy
        }
    }
}

struct RoutineCard: View {
    let routine: Routine
    let custom: [CustomExercise]
    var start: () -> Void
    var edit: () -> Void
    var duplicate: () -> Void
    var delete: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(routine.name.isEmpty ? "Untitled routine" : routine.name).font(.headline)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button("Edit", systemImage: "pencil", action: edit)
                    Button("Duplicate", systemImage: "plus.square.on.square", action: duplicate)
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Image(systemName: "ellipsis").font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary).frame(width: 32, height: 32)
                }
            }
            Text(exerciseNames)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Button(action: start) {
                Text("Start routine").frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
        .card()
        .contentShape(Rectangle())
        .onTapGesture(perform: edit)
        .confirmationDialog("Delete \(routine.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete routine", role: .destructive, action: delete)
        }
    }

    private var exerciseNames: String {
        let names = routine.orderedItems.compactMap { ExerciseLibrary.shared.exercise($0.exerciseID, custom: custom)?.name }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: ", ")
    }

    private var subtitle: String {
        let count = routine.items.count
        var text = "\(count) exercise\(count == 1 ? "" : "s")"
        if let last = routine.lastPerformed {
            text += " · last done \(last.formatted(.relative(presentation: .named)))"
        }
        return text
    }
}

struct WorkoutSummaryRow: View {
    let workout: Workout
    let metric: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(workout.startedAt.formatted(.dateTime.month(.abbreviated))).font(.caption2.weight(.semibold)).foregroundStyle(Color.brand)
                Text(workout.startedAt.formatted(.dateTime.day())).font(.number(18, weight: .bold))
            }
            .frame(width: 46, height: 46)
            .background(Color.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(details).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .card(padding: 12)
    }

    private var details: String {
        var parts = [workout.duration.shortDuration, "\(workout.completedSets.count) sets"]
        if workout.volumeKg > 0 { parts.append(Units.weight(workout.volumeKg, metric: metric, decimals: 0)) }
        if workout.activeCalories > 0 { parts.append("\(workout.activeCalories.whole) cal") }
        return parts.joined(separator: " · ")
    }
}
