import SwiftData
import SwiftUI

/// The workout in progress: log sets, rest between them, finish.
struct ActiveWorkoutView: View {
    @Bindable var workout: Workout
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var custom: [CustomExercise]

    @State private var showPicker = false
    @State private var confirmFinish = false
    @State private var confirmDiscard = false
    @State private var infoFor: ExerciseInfo?
    @State private var chatTopic: ChatTopic?
    @State private var guided: GuidedLaunch?
    @State private var warmMoves: [FlexMove] = []
    @State private var coolMoves: [FlexMove] = []
    @Environment(WorkoutPresenter.self) private var presenter
    private let rest = RestTimer.shared
    private let watch = WatchLink.shared

    private var doneSets: Int { workout.completedSets.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    if !workout.exercises.isEmpty {
                        routineRow(warmUp: true)
                    }
                    ForEach(workout.orderedExercises) { exercise in
                        ExerciseBlock(exercise: exercise,
                                      info: ExerciseLibrary.shared.exercise(exercise.exerciseID, custom: custom),
                                      metric: profile.usesMetric,
                                      showInfo: { infoFor = $0 },
                                      askCoach: { chatTopic = ChatTopic(question: nil, exercise: $0) },
                                      remove: { context.delete(exercise) })
                    }
                    Button { showPicker = true } label: {
                        Label("Add exercises", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                    if !workout.exercises.isEmpty {
                        routineRow(warmUp: false)
                    }
                    Button("Discard workout", role: .destructive) { confirmDiscard = true }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 8)
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, rest.remaining == nil ? 40 : 140)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                RestTimerBar()
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "chevron.down").fontWeight(.semibold) }
                        .accessibilityLabel("Minimize")
                }
                ToolbarItem(placement: .principal) {
                    if workout.clockStarted {
                        TimelineView(.periodic(from: .now, by: 1)) { _ in
                            HStack(spacing: 6) {
                                if workout.isPaused { Image(systemName: "pause.fill").font(.caption) }
                                Text(workout.duration.clock).font(.number(17).monospacedDigit())
                            }
                            .foregroundStyle(workout.isPaused ? Color.secondary : Color.primary)
                        }
                    } else {
                        Text("Ready").font(.headline)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Finish") { confirmFinish = true }
                        .fontWeight(.semibold)
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { ids in
                    for id in ids { WorkoutActions.add(exerciseID: id, to: workout, in: context) }
                }
            }
            .sheet(item: $infoFor) { e in
                NavigationStack { ExerciseDetailView(exercise: e, metric: profile.usesMetric, showsHistory: true, duringWorkout: true) }
            }
            .sheet(item: $chatTopic) { t in
                CoachChatView(profile: profile, focus: t.exercise, starter: t.question)
            }
            .fullScreenCover(item: $guided, onDismiss: { UIApplication.shared.isIdleTimerDisabled = true }) { g in
                GuidedSessionView(title: g.warmUp ? "Warm-up" : "Cool-down", steps: g.steps) {
                    if g.warmUp { workout.warmupDone = true } else { workout.cooldownDone = true }
                }
            }
            .onChange(of: doneSets) { WorkoutRemote.syncWatch() }
            .onChange(of: workout.exercises.count) { WorkoutRemote.syncWatch() }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .task(id: workout.exercises.count) {
                warmMoves = routineMoves(warmUp: true)
                coolMoves = routineMoves(warmUp: false)
            }
            .confirmationDialog(doneSets == 0 ? "No sets are checked off yet" : "Finish workout?",
                                isPresented: $confirmFinish, titleVisibility: .visible) {
                if doneSets > 0 {
                    Button("Finish and save") { finish() }
                } else {
                    Button("Discard workout", role: .destructive) { discard() }
                }
                Button("Keep going", role: .cancel) {}
            } message: {
                Text(doneSets == 0 ? "Tap the check next to each set you complete." : "Sets that aren't checked off won't be saved.")
            }
            .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button("Discard workout", role: .destructive) { discard() }
            }
        }
    }

    private var readyCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ready when you are").font(.headline)
            Text(workout.exercises.isEmpty ? "What are you doing today? The clock and your Apple Watch start when you tap Start."
                 : "Look over your exercises and get set up. The clock and your Apple Watch start when you tap Start.")
                .font(.subheadline).foregroundStyle(.secondary)
            if workout.exercises.isEmpty {
                Button { showPicker = true } label: {
                    Label("Add exercises", systemImage: "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.primary)
                Text("Add at least one exercise to start.").font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                Haptics.success()
                WorkoutActions.beginClock(workout)
            } label: {
                Label("Start workout", systemImage: "play.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.primary)
            .disabled(workout.exercises.isEmpty)
        }
        .card()
    }

    private var clockControls: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.tap()
                if workout.isPaused { WorkoutActions.resume(workout) } else { WorkoutActions.pause(workout) }
            } label: {
                Label(workout.isPaused ? "Resume" : "Pause", systemImage: workout.isPaused ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
            DatePicker("Started", selection: Binding(get: { workout.startedAt }, set: { workout.startedAt = min($0, Date()) }),
                       in: ...Date(), displayedComponents: .hourAndMinute)
                .labelsHidden()
                .accessibilityLabel("Start time")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Workout name", text: $workout.name)
                .font(.title2.weight(.bold))
                .onSubmit { watch.send(title: workout.name) }
            if workout.clockStarted { clockControls } else { readyCard }
            HStack(spacing: 22) {
                StatValue(value: Units.weight(workout.volumeKg, metric: profile.usesMetric, decimals: 0), caption: "Volume")
                StatValue(value: "\(doneSets)", caption: "Sets")
                if watch.isConnected {
                    StatValue(value: watch.metrics.heartRate > 0 ? watch.metrics.heartRate.whole : "--", caption: "♥ BPM")
                    StatValue(value: watch.metrics.activeCalories.whole, caption: "Cal")
                }
            }
            if watch.isConnected {
                Label("Recording on Apple Watch", systemImage: "applewatch")
                    .font(.caption.weight(.medium)).foregroundStyle(Color.positive)
            }
        }
        .padding(.top, 4)
    }

    struct GuidedLaunch: Identifiable {
        let id = UUID()
        let warmUp: Bool
        let steps: [GuidedStep]
    }

    /// The moves for this workout's warm-up or cool-down, picked from the exercises in it.
    private func routineMoves(warmUp: Bool) -> [FlexMove] {
        let input = Coach.input(profile: profile, context: context)
        let patterns = Set(workout.exercises.compactMap { CoachLibrary.shared.exercise($0.exerciseID)?.pattern })
        return warmUp ? ProgramEngine.warmUp(patterns: patterns, input: input)
                      : ProgramEngine.coolDown(patterns: patterns, input: input)
    }

    /// Warm-up at the top and cool-down at the bottom, each with a play button and a check-off.
    private func routineRow(warmUp: Bool) -> some View {
        let done = warmUp ? workout.warmupDone : workout.cooldownDone
        let moves = warmUp ? warmMoves : coolMoves
        let minutes = max(1, GuidedStep.steps(for: moves).reduce(0) { $0 + $1.seconds } / 60)
        return HStack(spacing: 12) {
            Button {
                guided = GuidedLaunch(warmUp: warmUp, steps: GuidedStep.steps(for: moves))
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: warmUp ? "flame" : "wind").foregroundStyle(Color.brand)
                        .frame(width: 40, height: 40).background(Color.brand.opacity(0.12), in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(warmUp ? "Warm-up" : "Cool-down").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text("\(minutes) min · \(moves.count) moves · tap to start").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.brand)
                }
            }
            .buttonStyle(.plain)
            .disabled(moves.isEmpty)
            Button {
                if warmUp { workout.warmupDone.toggle() } else { workout.cooldownDone.toggle() }
                done ? Haptics.tap() : Haptics.success()
            } label: {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(done ? Color.white : Color.secondary)
                    .frame(width: 40, height: 36)
                    .background(done ? Color.positive : Color.cardRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Mark \(warmUp ? "warm-up" : "cool-down") not done" : "Check off \(warmUp ? "warm-up" : "cool-down")")
        }
        .card(padding: 12)
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
            .stroke(Color.positive, lineWidth: done ? 2 : 0))
    }

    private func finish() {
        WorkoutActions.finish(workout, bodyWeightKg: weights.first?.kg ?? profile.startWeightKg, in: context)
        let notes = Coach.learn(from: workout, profile: profile, context: context)
        presenter.pendingSummary = WorkoutSummary(name: workout.name, duration: workout.duration,
                                                  sets: workout.completedSets.count, volumeKg: workout.volumeKg,
                                                  planDayID: workout.planDayID, notes: notes)
        Haptics.success()
        dismiss()
    }

    private func discard() {
        dismiss()
        WorkoutActions.discard(workout, in: context)
    }
}

// MARK: - Exercise block

struct ExerciseBlock: View {
    @Bindable var exercise: WorkoutExercise
    let info: ExerciseInfo?
    let metric: Bool
    var showInfo: (ExerciseInfo) -> Void
    var askCoach: (ExerciseInfo) -> Void = { _ in }
    var remove: () -> Void
    @Environment(\.modelContext) private var context
    @State private var previous: [WorkoutSet] = []

    private var targetText: String? {
        guard exercise.repHigh > 0 else { return nil }
        let timed = CoachLibrary.shared.exercise(exercise.exerciseID)?.isTimed == true
        return "Target: \(exercise.repLow)–\(exercise.repHigh) \(timed ? "seconds" : "reps") per set"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button { if let info { showInfo(info) } } label: {
                    HStack(spacing: 12) {
                        ExerciseThumb(exercise: info, size: 44)
                        Text(exercise.name).font(.headline).foregroundStyle(Color.brand).lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
                Spacer()
                Menu {
                    if let info {
                        Button("How to do it", systemImage: "questionmark.circle") { showInfo(info) }
                        Button("Ask the coach", systemImage: "bubble.left.and.bubble.right") { askCoach(info) }
                    }
                    Menu("Rest timer: \(exercise.restSeconds == 0 ? "Off" : TimeInterval(exercise.restSeconds).clock)") {
                        ForEach([0, 30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { s in
                            Button(s == 0 ? "Off" : TimeInterval(s).clock) { exercise.restSeconds = s }
                        }
                    }
                    Button("Remove exercise", systemImage: "trash", role: .destructive, action: remove)
                } label: {
                    Image(systemName: "ellipsis").font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary).frame(width: 34, height: 34)
                }
            }

            if let targetText {
                Label(targetText, systemImage: "target").font(.footnote.weight(.medium)).foregroundStyle(Color.brand)
            }

            TextField("Notes", text: $exercise.notes, axis: .vertical)
                .font(.footnote)
                .foregroundStyle(.secondary)

            if ActivityCatalog.isTimeBased(info) {
                cardioRows
            } else {
                strengthRows
            }

            Button {
                WorkoutActions.addSet(to: exercise, in: context)
                Haptics.tap()
            } label: {
                Label(ActivityCatalog.isTimeBased(info) ? "Add round" : "Add set", systemImage: "plus").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .card(padding: 14)
        .task { previous = WorkoutActions.previousSets(for: exercise.exerciseID, excluding: exercise.workout, in: context) }
    }

    @ViewBuilder private var cardioRows: some View {
        let distance = ActivityCatalog.tracksDistance(exercise.exerciseID)
        if let watch = ActivityCatalog.watchType(for: exercise.exerciseID), HealthManager.shared.isEnabled {
            Button {
                HealthManager.shared.startWatchWorkout(activity: watch.type, indoor: watch.indoor)
                Haptics.success()
            } label: {
                Label("Start on Apple Watch", systemImage: "applewatch").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                Text("#").frame(width: 34)
                Text("MIN").frame(maxWidth: .infinity)
                if distance { Text(metric ? "KM" : "MI").frame(maxWidth: .infinity) }
                Image(systemName: "checkmark").frame(width: 40)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            ForEach(Array(exercise.orderedSets.enumerated()), id: \.element.persistentModelID) { index, set in
                CardioSetRow(item: set, number: "\(index + 1)", metric: metric, showsDistance: distance,
                             delete: { context.delete(set) })
            }
        }
    }

    private var strengthRows: some View {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Text("SET").frame(width: 34)
                    Text("PREVIOUS").frame(maxWidth: .infinity)
                    Text(Units.weightUnit(metric: metric).uppercased()).frame(width: 72)
                    Text("REPS").frame(width: 60)
                    Image(systemName: "checkmark").frame(width: 40)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)

                ForEach(Array(exercise.orderedSets.enumerated()), id: \.element.persistentModelID) { index, set in
                    SetRow(item: set, number: workingNumber(index), previous: index < previous.count ? previous[index] : nil,
                           metric: metric, restSeconds: exercise.restSeconds,
                           delete: { context.delete(set) })
                }
            }
    }

    /// Warm-ups don't count toward set numbers.
    private func workingNumber(_ index: Int) -> String {
        let sets = exercise.orderedSets
        let set = sets[index]
        if set.kind != .normal { return set.kind.short }
        return "\(sets[...index].filter { $0.kind == .normal }.count)"
    }
}

struct SetRow: View {
    @Bindable var item: WorkoutSet
    let number: String
    let previous: WorkoutSet?
    let metric: Bool
    let restSeconds: Int
    var delete: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Picker("Set type", selection: Binding(get: { item.kind }, set: { item.kind = $0 })) {
                    ForEach(SetKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Button("Delete set", systemImage: "trash", role: .destructive, action: delete)
            } label: {
                Text(number)
                    .font(.number(15, weight: .bold))
                    .foregroundStyle(item.kind == .normal ? Color.primary : kindColor)
                    .frame(width: 34, height: 36)
            }

            Button {
                if let previous {
                    item.weightKg = previous.weightKg
                    item.reps = previous.reps
                }
            } label: {
                Text(previous.map { "\(Units.liftValue($0.weightKg, metric: metric).clean) × \($0.reps)" } ?? "—")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)

            DecimalField(placeholder: previous.map { Units.liftValue($0.weightKg, metric: metric).clean } ?? "0",
                         value: Binding(get: { Units.liftValue(item.weightKg, metric: metric) },
                                        set: { item.weightKg = Units.kg(from: $0, metric: metric) }),
                         font: .number(16, weight: .semibold), alignment: .center)
                .frame(width: 72, height: 36)
                .background(fieldBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            DecimalField(placeholder: previous.map { "\($0.reps)" } ?? "0",
                         value: Binding(get: { Double(item.reps) }, set: { item.reps = max(0, Int($0)) }),
                         font: .number(16, weight: .semibold), alignment: .center)
                .frame(width: 60, height: 36)
                .background(fieldBackground, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Button(action: toggle) {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(item.isDone ? Color.white : Color.secondary)
                    .frame(width: 40, height: 36)
                    .background(item.isDone ? Color.positive : Color.cardRaised,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Mark set not done" : "Complete set")
        }
        .padding(.vertical, 2)
        .background(item.isDone ? Color.positive.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(.snappy(duration: 0.2), value: item.isDone)
    }

    private var fieldBackground: Color { item.isDone ? .clear : .cardRaised }

    private var kindColor: Color {
        switch item.kind {
        case .warmup: return .orange
        case .drop: return .purple
        case .failure: return .red
        case .normal: return .primary
        }
    }

    private func toggle() {
        // Empty fields take the "previous" values, like a placeholder.
        if !item.isDone, let previous {
            if item.weightKg == 0 { item.weightKg = previous.weightKg }
            if item.reps == 0 { item.reps = previous.reps }
        }
        item.isDone.toggle()
        item.completedAt = item.isDone ? Date() : nil
        if item.isDone {
            Haptics.success()
            if restSeconds > 0 { RestTimer.shared.start(seconds: restSeconds) }
        } else {
            Haptics.tap()
        }
    }
}

// MARK: - Rest timer

struct RestTimerBar: View {
    private let rest = RestTimer.shared

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
            if let remaining = rest.remaining {
                VStack(spacing: 10) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.brand.opacity(0.18))
                            Capsule().fill(Color.brand).frame(width: geo.size.width * rest.progress)
                        }
                    }
                    .frame(height: 5)
                    HStack {
                        Button("−15") { rest.adjust(by: -15) }.buttonStyle(.soft)
                        Spacer()
                        VStack(spacing: 0) {
                            Text(remaining.clock).font(.number(26, weight: .bold).monospacedDigit())
                            Text("Rest").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("+15") { rest.adjust(by: 15) }.buttonStyle(.soft)
                        Button("Skip") { rest.stop() }.buttonStyle(.soft)
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
                .padding(.horizontal, 12)
                .padding(.bottom, 4)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}


/// One round of cardio or a sport: minutes and, where it makes sense, distance.
struct CardioSetRow: View {
    @Bindable var item: WorkoutSet
    let number: String
    let metric: Bool
    let showsDistance: Bool
    var delete: () -> Void

    private var perUnit: Double { metric ? 1000 : 1609.344 }

    var body: some View {
        HStack(spacing: 6) {
            Menu {
                Button("Delete", systemImage: "trash", role: .destructive, action: delete)
            } label: {
                Text(number).font(.number(15, weight: .bold)).foregroundStyle(.primary).frame(width: 34, height: 36)
            }
            DecimalField(placeholder: "0",
                         value: Binding(get: { (item.durationSeconds / 60 * 10).rounded() / 10 },
                                        set: { item.durationSeconds = max(0, $0) * 60 }),
                         font: .number(16, weight: .semibold), alignment: .center)
                .frame(maxWidth: .infinity, minHeight: 36)
                .background(item.isDone ? Color.clear : Color.cardRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            if showsDistance {
                DecimalField(placeholder: "0",
                             value: Binding(get: { (item.distanceMeters / perUnit * 100).rounded() / 100 },
                                            set: { item.distanceMeters = max(0, $0) * perUnit }),
                             font: .number(16, weight: .semibold), alignment: .center)
                    .frame(maxWidth: .infinity, minHeight: 36)
                    .background(item.isDone ? Color.clear : Color.cardRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            Button {
                item.isDone.toggle()
                item.completedAt = item.isDone ? Date() : nil
                if item.isDone { Haptics.success() }
            } label: {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(item.isDone ? Color.white : Color.secondary)
                    .frame(width: 40, height: 36)
                    .background(item.isDone ? Color.positive : Color.cardRaised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Mark not done" : "Complete")
        }
        .padding(.vertical, 2)
        .background(item.isDone ? Color.positive.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
