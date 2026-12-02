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
            if manager.nextUp != nil || manager.countdownEnd != nil { setsPage }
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
            Button("End workout", role: .destructive) { manager.end() }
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
