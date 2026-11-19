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

enum AppTab: Hashable { case today, train, coach, progress, me }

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
}

struct MainTabs: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var activeWorkouts: [Workout]
    @State private var tab: AppTab = .today
    @State private var presenter = WorkoutPresenter()
    @State private var showAssessment = false
    @AppStorage("assessmentPrompted") private var assessmentPrompted = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var showLogFood = false
    @State private var walkLaunch: WalkProgram?
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    private let watch = WatchLink.shared

    var body: some View {
        TabView(selection: $tab) {
            TodayView(profile: profile)
                .tabItem { Label("Today", systemImage: "circle.dashed.inset.filled") }
                .tag(AppTab.today)
            TrainView(profile: profile)
                .tabItem { Label("Train", systemImage: "dumbbell") }
                .tag(AppTab.train)
            CoachView(profile: profile)
                .tabItem { Label("Coach", systemImage: "sparkles") }
                .tag(AppTab.coach)
            ProgressScreen(profile: profile)
                .tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }
                .tag(AppTab.progress)
            SettingsView(profile: profile)
                .tabItem { Label("Me", systemImage: "person.crop.circle") }
                .tag(AppTab.me)
        }
        .environment(presenter)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let workout = activeWorkouts.first, !presenter.isPresented {
                ActiveWorkoutBar(workout: workout) { presenter.isPresented = true }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 56)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(isPresented: $presenter.isPresented, onDismiss: {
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
        .onOpenURL { url in if let route = AppRoute(url: url) { open(route) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, let route = WidgetSync.takePendingRoute() { open(route) }
        }
        .onAppear {
            if profile.assessment == nil && !assessmentPrompted {
                assessmentPrompted = true
                showAssessment = true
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
            if !activeWorkouts.isEmpty { presenter.isPresented = true } else { tab = .train }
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
                    .background(Color.accentColor, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(workout.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        if let remaining = rest.remaining {
                            Text("Rest \(remaining.clock)").font(.caption.monospacedDigit()).foregroundStyle(Color.accentColor)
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
