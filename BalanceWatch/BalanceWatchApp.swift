import HealthKit
import SwiftUI
import WatchKit

final class WatchDelegate: NSObject, WKApplicationDelegate {
    /// Called when the iPhone starts a workout and opens this app.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        WorkoutManager.shared.start(configuration: workoutConfiguration)
    }
}

@main
struct BalanceWatchApp: App {
    @WKApplicationDelegateAdaptor(WatchDelegate.self) private var delegate

    init() { WaterLink.shared.activate() }

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                WatchRootView()
            }
        }
    }
}

struct WatchRootView: View {
    private let manager = WorkoutManager.shared

    var body: some View {
        Group {
            if manager.isRunning {
                SessionView()
            } else if let summary = manager.savedSummary {
                SummaryView(summary: summary)
            } else {
                StartView()
            }
        }
        .task { await manager.requestAuthorization() }
    }
}

struct StartView: View {
    private let manager = WorkoutManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if let next = WaterLink.shared.nextWorkout, !next.exercises.isEmpty {
                    PlanStartCard(workout: next)
                }
                WaterCard()
                startButton("Strength", symbol: "dumbbell.fill", activity: .traditionalStrengthTraining)
                startButton("Functional", symbol: "figure.cross.training", activity: .functionalStrengthTraining)
                startButton("Cardio", symbol: "figure.mixed.cardio", activity: .mixedCardio)
                startButton("Walk", symbol: "figure.walk", activity: .walking)
                if let error = manager.lastError {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Balance")
    }

    private func startButton(_ title: String, symbol: String, activity: HKWorkoutActivityType) -> some View {
        Button { manager.start(activity: activity) } label: {
            HStack {
                Image(systemName: symbol).font(.title3).foregroundStyle(Color.accentColor)
                    .frame(width: 34)
                Text(title).font(.headline)
                Spacer()
            }
            .padding(.vertical, 6)
        }
    }
}

struct SessionView: View {
    private let manager = WorkoutManager.shared
    @State private var confirmEnd = false

    var body: some View {
        TabView {
            if PlanSession.shared.isActive { PlanSetPage() }
            else if manager.nextUp != nil || manager.countdownEnd != nil { setsPage }
            metricsPage
            controlsPage
        }
        .tabViewStyle(.verticalPage)
        .navigationBarBackButtonHidden()
    }

    private var metricsPage: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 4) {
                Text(manager.title).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                Text(manager.elapsed(at: context.date).watchClock)
                    .font(.system(size: 36, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.accentColor)
                HStack(spacing: 4) {
                    Text(manager.metrics.heartRate > 0 ? "\(Int(manager.metrics.heartRate))" : "--")
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                    Image(systemName: "heart.fill").foregroundStyle(.red).font(.body)
                }
                HStack(spacing: 4) {
                    Text("\(Int(manager.metrics.activeCalories))")
                        .font(.system(size: 30, weight: .semibold, design: .rounded))
                    Text("CAL").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                }
                if manager.state == .paused {
                    Text("Paused").font(.footnote.weight(.semibold)).foregroundStyle(.yellow)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
        }
    }

    /// Next set, "Done set" and the rest countdown, so she doesn't have to pick up her phone.
    private var setsPage: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            VStack(spacing: 6) {
                if let end = manager.countdownEnd, end > context.date {
                    Text(manager.countdownLabel.uppercased()).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text(end.timeIntervalSince(context.date).rounded(.up).watchClock)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                } else if let next = manager.nextUp {
                    Text("UP NEXT").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text(next).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(3)
                        .minimumScaleFactor(0.8)
                }
                if manager.countdownEnd != nil, manager.countdownLabel == "Rest" {
                    if let next = manager.nextUp {
                        Text(next).font(.caption2).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.center)
                    }
                    Button("Skip rest") { manager.skipRest() }
                        .font(.footnote)
                } else if manager.nextUp != nil {
                    Button { manager.completeSet() } label: {
                        Label("Done set", systemImage: "checkmark").font(.headline)
                    }
                    .tint(.green)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var controlsPage: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack {
                    Button { confirmEnd = true } label: { Image(systemName: "xmark") }
                        .tint(.red)
                        .font(.title2)
                    Text("End").font(.footnote)
                }
                VStack {
                    Button {
                        manager.state == .paused ? manager.resume() : manager.pause()
                    } label: {
                        Image(systemName: manager.state == .paused ? "play.fill" : "pause.fill")
                    }
                    .tint(.yellow)
                    .font(.title2)
                    Text(manager.state == .paused ? "Resume" : "Pause").font(.footnote)
                }
            }
        }
        .confirmationDialog("End workout?", isPresented: $confirmEnd) {
            Button(PlanSession.shared.isActive ? "Finish and save" : "End workout", role: .destructive) {
                if PlanSession.shared.isActive { PlanSession.shared.finish() } else { manager.end() }
            }
        }
    }
}

struct SummaryView: View {
    let summary: LiveMetrics
    private let manager = WorkoutManager.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Label("Saved to Health", systemImage: "checkmark.circle.fill")
                    .font(.headline).foregroundStyle(.green)
                row("Time", summary.elapsed.watchClock)
                row("Calories", "\(Int(summary.activeCalories))")
                if summary.averageHeartRate > 0 { row("Avg heart rate", "\(Int(summary.averageHeartRate)) bpm") }
                Button("Done") { WorkoutManager.shared.clearSummary() }
                    .padding(.top, 6)
            }
        }
        .navigationTitle("Nice work")
    }

    private func row(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold))
        }
    }
}

extension TimeInterval {
    var watchClock: String {
        let t = Int(self)
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
                         : String(format: "%02d:%02d", t / 60, t % 60)
    }
}


/// Water on the watch: today's total, centered, and a big + 8 oz button.
struct WaterCard: View {
    private let water = WaterLink.shared
    private let blue = Color(red: 0.23, green: 0.56, blue: 0.85)

    var body: some View {
        VStack(spacing: 2) {
            Text("WATER").font(.caption2.weight(.bold)).foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1)).tracking(0.5)
            Text("\(Int(water.todayOz)) oz").font(.system(.title2, design: .rounded).weight(.bold))
            Text("of \(Int(water.goalOz)) oz").font(.caption2).foregroundStyle(.secondary)
            Button {
                water.add(8)
                WKInterfaceDevice.current().play(.success)
            } label: {
                Text("+ 8 oz").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(blue)
            .padding(.top, 6)
            .accessibilityLabel("Add 8 ounces of water")
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.vertical, 6)
    }
}


/// Today's planned workout, ready to run on the watch alone.
struct PlanStartCard: View {
    let workout: WatchPlanWorkout

    var body: some View {
        VStack(spacing: 2) {
            Text("TODAY").font(.caption2.weight(.bold)).foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1))
            Text(workout.name).font(.headline).lineLimit(1)
            Text("\(workout.focus) · \(workout.exercises.count) moves").font(.caption2).foregroundStyle(.secondary)
                .lineLimit(2).multilineTextAlignment(.center)
            Button { PlanSession.shared.start(workout) } label: {
                Text("Start on Watch").font(.headline).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.05, green: 0.49, blue: 0.48))
            .padding(.top, 6)
            Text("No phone needed").font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.vertical, 6)
    }
}

/// One set at a time: turn the Digital Crown to change weight or reps, tap Done set.
struct PlanSetPage: View {
    private let session = PlanSession.shared
    private let manager = WorkoutManager.shared
    private enum Field { case weight, reps }
    @State private var field: Field = .weight
    @State private var crown: Double = 0
    @State private var confirmFinish = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            VStack(spacing: 4) {
                if let end = manager.countdownEnd, end > context.date {
                    Text("REST").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                    Text(end.timeIntervalSince(context.date).rounded(.up).watchClock)
                        .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.accentColor)
                    if let e = session.current {
                        Text("Next: \(e.name)").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Button("Skip rest") { manager.clearRest() }.font(.footnote)
                } else if let e = session.current, let plan = session.plan {
                    Text("\(e.name.uppercased()) · SET \(session.setIndex + 1) OF \(e.sets)")
                        .font(.caption2.weight(.bold)).foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1))
                        .lineLimit(2).multilineTextAlignment(.center)
                    HStack(spacing: 6) {
                        if e.weight > 0 || session.weight > 0 {
                            valueChip(Self.format(session.weight) + " " + plan.unit, selected: field == .weight) { select(.weight) }
                        }
                        valueChip("\(session.reps) \(e.timed ? "sec" : "reps")", selected: field == .reps || (e.weight == 0 && session.weight == 0)) { select(.reps) }
                    }
                    Text(manager.metrics.heartRate > 0 ? "♥ \(Int(manager.metrics.heartRate))" : "Turn the Crown to change")
                        .font(.caption2).foregroundStyle(.secondary)
                    Button { session.doneSet() } label: {
                        Label("Done set", systemImage: "checkmark").font(.headline).frame(maxWidth: .infinity)
                    }
                    .tint(.green)
                    Button("Skip move") { session.skipExercise() }.font(.caption2).buttonStyle(.plain).foregroundStyle(.secondary)
                } else {
                    Image(systemName: "checkmark.seal.fill").font(.title).foregroundStyle(.green)
                    Text("All sets done").font(.headline)
                    Button("Finish and save") { session.finish() }.tint(.green)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .focusable()
        .digitalCrownRotation($crown, from: -1000, through: 1000, by: 1, sensitivity: .low, isContinuous: true, isHapticFeedbackEnabled: true)
        .onChange(of: crown) { old, new in
            let delta = Int((new - old).rounded())
            guard delta != 0 else { return }
            let usesWeight = (session.current?.weight ?? 0) > 0 || session.weight > 0
            if field == .weight && usesWeight {
                session.weight = max(0, session.weight + Double(delta) * session.step)
            } else {
                session.reps = max(1, session.reps + delta)
            }
        }
    }

    private func select(_ f: Field) { field = f }

    private func valueChip(_ text: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.system(.title3, design: .rounded).weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(selected ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    static func format(_ v: Double) -> String {
        v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
    }
}
