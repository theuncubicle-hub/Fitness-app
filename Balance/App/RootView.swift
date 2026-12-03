import SwiftData
import SwiftUI

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var profiles: [UserProfile]

    var body: some View {
        Group {
            if let profile = profiles.first, profile.onboarded {
                MainTabs(profile: profile)
            } else {
                OnboardingView(existing: profiles.first)
            }
        }
        .tint(Color.brand)
        .onAppear(perform: syncHealthFlag)
        .onChange(of: profiles.first?.healthEnabled) { _, _ in syncHealthFlag() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await importLatestWeight()
                    await Walking.refreshSteps(context)
                    WidgetSync.update(context)
                }
            } else if phase == .background {
                WidgetSync.update(context)
            }
        }
    }

    private func syncHealthFlag() {
        HealthManager.shared.isEnabled = profiles.first?.healthEnabled ?? false
    }

    /// Pulls in a newer weight from Health (e.g. a smart scale) so goals stay current.
    private func importLatestWeight() async {
        syncHealthFlag()
        guard let latest = await HealthManager.shared.latestWeight() else { return }
        let newest = try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])).first
        if let newest, newest.date >= latest.date.addingTimeInterval(-60) { return }
        context.insert(WeightEntry(date: latest.date, kg: latest.kg, fromHealth: true))
    }
}

enum AppTab: Hashable { case today, workout, coach, nutrition, progress }

/// Opens the coach from the "Ask Coach" button on any tab.
@Observable
final class CoachPresenter {
    var isPresented = false
}

struct AskCoachButton: View {
    @Bindable var profile: UserProfile
    @Environment(CoachPresenter.self) private var coach

    var body: some View {
        let p = CoachSettings.shared.persona
        Button { coach.isPresented = true } label: {
            HStack(spacing: 6) {
                Image(p.headshot).resizable().scaledToFill().frame(width: 26, height: 26).clipShape(Circle())
                    .background(p.tint, in: Circle())
                Text("Ask \(p.name)").font(.subheadline.weight(.semibold))
            }
        }
        .accessibilityLabel("Ask \(p.name)")
    }
}

/// Her initial in a circle; opens profile and settings.
struct ProfileButton: View {
    @Bindable var profile: UserProfile
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            Text(String(profile.name.prefix(1)).uppercased().ifEmpty("B"))
                .font(.subheadline.weight(.bold)).foregroundStyle(.white)
                .frame(width: 34, height: 34).background(Color.brand, in: Circle())
        }
        .accessibilityLabel("Profile and settings")
        .sheet(isPresented: $show) { SettingsView(profile: profile, inSheet: true) }
    }
}

/// Shared state for the workout in progress.
@Observable
final class WorkoutPresenter {
    var isPresented = false
    /// Set when a workout finishes; shown once the workout sheet closes.
    var pendingSummary: WorkoutSummary?
    var summary: WorkoutSummary?
}

struct WorkoutSummary: Identifiable {
    let id = UUID()
    let name: String
    let duration: TimeInterval
    let sets: Int
    let volumeKg: Double
    let planDayID: String
    let notes: [CoachNote]
    var records: [String] = []
}

struct MainTabs: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var activeWorkouts: [Workout]
    @State private var tab: AppTab = .today
    @State private var presenter = WorkoutPresenter()
    @State private var coach = CoachPresenter()
    @State private var showAssessment = false
    @State private var showCoachPicker = false
    @AppStorage("assessmentPrompted") private var assessmentPrompted = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showLogFood = false
    @State private var walkLaunch: WalkProgram?
    @State private var greeting: CoachGreeting?
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    private let watch = WatchLink.shared

    var body: some View {
        TabView(selection: $tab) {
            TodayView(profile: profile, openTab: { tab = $0 })
                .tabItem { Label("Today", systemImage: "circle.dashed.inset.filled") }
                .tag(AppTab.today)
            TrainView(profile: profile)
                .tabItem { Label("Workout", systemImage: "dumbbell") }
                .tag(AppTab.workout)
            CoachChatView(profile: profile, asTab: true)
                .tabItem { Label("Coach", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(AppTab.coach)
            AddFoodView(day: Date().startOfDay, meal: Meal.now, asTab: true, profile: profile)
                .tabItem { Label("Nutrition", systemImage: "fork.knife") }
                .tag(AppTab.nutrition)
            ProgressScreen(profile: profile)
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)
        }
        .environment(presenter)
        .environment(coach)
        .sheet(isPresented: $coach.isPresented) {
            CoachChatView(profile: profile)
                .environment(presenter)
                .environment(coach)
        }
        .sheet(isPresented: $showCoachPicker) {
            CoachPickerView(profile: profile, firstTime: true)
                .interactiveDismissDisabled()
        }
        .onChange(of: presenter.isPresented) { _, showing in
            // Starting a workout from the coach: close the coach first, then open the workout.
            guard showing, coach.isPresented else { return }
            presenter.isPresented = false
            coach.isPresented = false
            Task { try? await Task.sleep(for: .milliseconds(450)); presenter.isPresented = true }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let workout = activeWorkouts.first, workout.clockStarted, !presenter.isPresented, tab != .coach {
                ActiveWorkoutBar(workout: workout) { presenter.isPresented = true }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $presenter.isPresented, onDismiss: {
            // Closed a workout she never started: don't leave it parked in the bar.
            if let w = activeWorkouts.first, !w.clockStarted,
               !w.exercises.contains(where: { $0.sets.contains(where: \.isDone) }), !w.warmupDone {
                WorkoutActions.discard(w, in: context)
            }
            if let s = presenter.pendingSummary {
                presenter.pendingSummary = nil
                presenter.summary = s
            }
        }) {
            if let workout = activeWorkouts.first {
                ActiveWorkoutView(workout: workout, profile: profile)
                    .environment(presenter)
                    .interactiveDismissDisabled(false)
            }
        }
        .sheet(item: $presenter.summary) { s in
            WorkoutDoneView(summary: s, profile: profile)
                .environment(presenter)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showAssessment) { AssessmentFlow(profile: profile) }
        .sheet(isPresented: $showLogFood) { AddFoodView(day: Date().startOfDay, meal: Meal.now) }
        .fullScreenCover(item: $walkLaunch) { p in
            let data = Walking.load(context)
            WalkSessionView(model: WalkSessionModel(program: p, metric: profile.usesMetric,
                                                    bodyWeightKg: weights.first?.kg ?? profile.startWeightKg, firstName: profile.name,
                                                    stepsToday: Walking.steps(on: Date(), data), stepGoal: data.stepGoal))
        }
        .overlay {
            if let g = greeting {
                CoachGreetingOverlay(greeting: g, profile: profile, act: { action in
                    withAnimation(.snappy) { greeting = nil }
                    switch action {
                    case .workout: tab = .workout
                    case .logMeal: showLogFood = true
                    case .logWater:
                        context.insert(WaterEntry(oz: 8))
                        try? context.save()
                        Haptics.success()
                        Reminders.scheduleSoon()
                    case .today, .askName: tab = .today
                    }
                }, close: { withAnimation(.snappy) { greeting = nil } })
                .transition(.opacity)
                .zIndex(10)
            }
        }
        .onOpenURL { url in if let route = AppRoute(url: url) { open(route) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let route = WidgetSync.takePendingRoute() { open(route); return }
            if phase == .active { WaterSync.importPending(); showGreetingIfDue(); Reminders.scheduleSoon() }
        }
        .onAppear {
            if profile.assessment == nil && !assessmentPrompted {
                assessmentPrompted = true
                showAssessment = true
            } else if !CoachSettings.shared.hasChosen {
                showCoachPicker = true
            }
            Coach.repairPlan(profile: profile, context: context)
            showGreetingIfDue()
            if profile.assessment != nil { Task { await Reminders.requestPermissionIfNeeded(); await Reminders.schedule() } }
        }
        .onChange(of: showAssessment) { _, showing in
            if !showing && !CoachSettings.shared.hasChosen {
                Task { try? await Task.sleep(for: .milliseconds(500)); showCoachPicker = true }
            }
        }
        .onChange(of: watch.watchStartedWorkout) { _, started in
            guard started else { return }
            watch.watchStartedWorkout = false
            if activeWorkouts.isEmpty {
                let workout = Workout(name: "Workout")
                workout.recordedByWatch = true
                context.insert(workout)
                LiveActivities.startWorkout(name: workout.name)
            } else {
                activeWorkouts.first?.recordedByWatch = true
            }
            presenter.isPresented = true
        }
    }
}

extension MainTabs {
    /// The coach says hello when the app opens (not over setup screens or a workout).
    func showGreetingIfDue() {
        guard greeting == nil, CoachGreeting.isDue, CoachSettings.shared.hasChosen, profile.assessment != nil,
              !showAssessment, !showCoachPicker, !presenter.isPresented, !coach.isPresented else { return }
        CoachGreeting.markShown()
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            let g = await CoachGreeting.make(profile: profile, context: context)
            guard !presenter.isPresented, !coach.isPresented, !showAssessment, !showCoachPicker else { return }
            withAnimation(.snappy) { greeting = g }
        }
    }

    /// Opens the screen a widget, control or link asked for.
    func open(_ route: AppRoute) {
        switch route {
        case .today: tab = .today
        case .logFood:
            tab = .today
            showLogFood = true
        case .startWalk:
            let data = Walking.load(context)
            let gear = CardioGear.load(context)
            let id = Walking.suggested(data, assessment: profile.assessment, gear: gear)
            walkLaunch = WalkPrograms.program(id, level: profile.assessment?.level ?? .completeBeginner, gear: gear)
        case .workout:
            if !activeWorkouts.isEmpty { presenter.isPresented = true } else { tab = .workout }
        }
    }
}

/// Floating bar shown above the tabs while a workout is running.
struct ActiveWorkoutBar: View {
    let workout: Workout
    var open: () -> Void
    private let rest = RestTimer.shared

    var body: some View {
        Button(action: open) {
            HStack(spacing: 12) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.brand, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        if let remaining = rest.remaining {
                            Text("Rest \(remaining.clock)").font(.caption.monospacedDigit()).foregroundStyle(Color.brand)
                        } else {
                            Text(workout.duration.clock).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.up").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            }
            .padding(10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        }
        .buttonStyle(.plain)
    }
}
