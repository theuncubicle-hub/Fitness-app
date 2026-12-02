import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct BalanceWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        WaterWidget()
        StepsWidget()
        WorkoutLiveActivity()
        if #available(iOS 18.0, *) {
            LogFoodControl()
            StartWalkControl()
        }
    }
}

// MARK: - Timeline

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { SnapshotEntry(date: Date(), snapshot: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(SnapshotEntry(date: Date(), snapshot: context.isPreview ? .sample : (WidgetSnapshot.load()?.forToday() ?? .sample)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let snap = WidgetSnapshot.load()?.forToday() ?? .sample
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400 + 60)
        var entries = [SnapshotEntry(date: now, snapshot: snap)]
        // Reset food totals right after midnight.
        if var tomorrow = WidgetSnapshot.load() {
            tomorrow.date = midnight
            tomorrow.eaten = 0; tomorrow.protein = 0; tomorrow.carbs = 0; tomorrow.fat = 0; tomorrow.steps = 0
            entries.append(SnapshotEntry(date: midnight, snapshot: tomorrow))
        }
        completion(Timeline(entries: entries, policy: .after(min(midnight, now.addingTimeInterval(30 * 60)))))
    }
}

// MARK: - Today (calories, macros, steps)

struct TodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BalanceToday", provider: SnapshotProvider()) { entry in
            TodayWidgetView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { BrandColor.card }
        }
        .configurationDisplayName("Today")
        .description("Calories left, macros and steps, with quick buttons.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct TodayWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular: calorieGauge
        case .accessoryRectangular: rectangular
        case .accessoryInline:
            Text("\(snapshot.left) cal left · \(snapshot.steps.formatted()) steps").privacySensitive(snapshot.hideOnLockScreen)
        case .systemMedium: medium
        case .systemLarge: large
        default: small
        }
    }

    private var progress: Double { snapshot.budget > 0 ? min(1, Double(snapshot.eaten) / Double(snapshot.budget)) : 0 }

    private var ring: some View {
        ZStack {
            Circle().stroke(BrandColor.accent.opacity(0.15), lineWidth: 10)
            Circle().trim(from: 0, to: progress)
                .stroke(snapshot.left < 0 ? Color.red : BrandColor.accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                Text("\(abs(snapshot.left))").font(.system(.title2, design: .rounded).weight(.bold)).minimumScaleFactor(0.6)
                Text(snapshot.left < 0 ? "over" : "left").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var small: some View {
        VStack(spacing: 8) {
            ring.frame(width: 92, height: 92)
            HStack(spacing: 4) {
                Image(systemName: "figure.walk")
                Text(snapshot.steps.formatted())
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(BrandColor.positive)
        }
        .widgetURL(AppRoute.logFood.url)
    }

    private func macro(_ name: String, _ value: Int, _ target: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(name).font(.caption2).foregroundStyle(.secondary)
                Spacer()
                Text("\(value)/\(target)g").font(.caption2.monospacedDigit())
            }
            ProgressView(value: Double(min(value, target)), total: Double(max(target, 1))).tint(color)
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            ring.frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 7) {
                macro("Protein", snapshot.protein, snapshot.proteinTarget, BrandColor.protein)
                macro("Carbs", snapshot.carbs, snapshot.carbsTarget, BrandColor.carbs)
                macro("Fat", snapshot.fat, snapshot.fatTarget, BrandColor.fat)
                HStack(spacing: 10) {
                    Label(snapshot.steps.formatted(), systemImage: "figure.walk").foregroundStyle(BrandColor.positive)
                    Spacer()
                    Link(destination: AppRoute.logFood.url) {
                        Image(systemName: "plus").font(.caption.weight(.bold)).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(BrandColor.accent, in: Circle())
                    }
                }
                .font(.caption.weight(.semibold))
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Today").font(.headline)
                Spacer()
                if snapshot.streak > 0 {
                    Label("\(snapshot.streak)-day streak", systemImage: "flame.fill").font(.caption.weight(.semibold)).foregroundStyle(.orange)
                }
            }
            medium
            Divider()
            HStack(spacing: 12) {
                stepGauge.frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(snapshot.steps.formatted()) of \(snapshot.stepGoal.formatted()) steps").font(.subheadline.weight(.semibold))
                    Text("\(snapshot.walksThisWeek) of \(snapshot.walksTarget) walks this week").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let next = snapshot.nextWorkout {
                HStack {
                    Image(systemName: "dumbbell.fill").foregroundStyle(BrandColor.accent)
                    Text("Up next: \(next)\(snapshot.nextFocus.map { " · \($0)" } ?? "")").font(.subheadline)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                button("Log food", "fork.knife", .logFood)
                button("Walk", "figure.walk", .startWalk)
                button("Workout", "dumbbell", .workout)
            }
        }
    }

    private func button(_ title: String, _ symbol: String, _ route: AppRoute) -> some View {
        Link(destination: route.url) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(BrandColor.accent)
                .background(BrandColor.accent.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    private var stepGauge: some View {
        ZStack {
            Circle().stroke(BrandColor.positive.opacity(0.18), lineWidth: 6)
            Circle().trim(from: 0, to: min(1, Double(snapshot.steps) / Double(max(1, snapshot.stepGoal))))
                .stroke(BrandColor.positive, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
            Image(systemName: "figure.walk").font(.caption.weight(.bold)).foregroundStyle(BrandColor.positive)
        }
    }

    private var calorieGauge: some View {
        Gauge(value: progress) {
            Image(systemName: "fork.knife")
        } currentValueLabel: {
            Text("\(snapshot.left)").privacySensitive(snapshot.hideOnLockScreen)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetURL(AppRoute.logFood.url)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Label("Balance", systemImage: "circle.dashed.inset.filled").font(.caption2.weight(.semibold))
            Text("\(snapshot.left) cal left").font(.headline).privacySensitive(snapshot.hideOnLockScreen)
            Text("\(snapshot.steps.formatted()) steps · P \(snapshot.protein)g").font(.caption2).privacySensitive(snapshot.hideOnLockScreen)
        }
        .widgetURL(AppRoute.today.url)
    }
}

// MARK: - Steps

struct StepsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BalanceSteps", provider: SnapshotProvider()) { entry in
            StepsWidgetView(snapshot: entry.snapshot)
                .containerBackground(for: .widget) { BrandColor.card }
        }
        .configurationDisplayName("Steps and streak")
        .description("Your step goal, streak and walks this week.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct StepsWidgetView: View {
    let snapshot: WidgetSnapshot
    @Environment(\.widgetFamily) private var family

    private var progress: Double { min(1, Double(snapshot.steps) / Double(max(1, snapshot.stepGoal))) }

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: progress) { Image(systemName: "figure.walk") } currentValueLabel: {
                Text(snapshot.steps >= 1000 ? "\(snapshot.steps / 1000)k" : "\(snapshot.steps)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetURL(AppRoute.startWalk.url)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("\(snapshot.streak)-day streak", systemImage: "flame.fill").font(.caption2.weight(.semibold))
                Text("\(snapshot.steps.formatted()) steps").font(.headline)
                ProgressView(value: progress)
            }
            .widgetURL(AppRoute.startWalk.url)
        default:
            VStack(spacing: 8) {
                ZStack {
                    Circle().stroke(BrandColor.positive.opacity(0.18), lineWidth: 10)
                    Circle().trim(from: 0, to: progress)
                        .stroke(BrandColor.positive, style: StrokeStyle(lineWidth: 10, lineCap: .round)).rotationEffect(.degrees(-90))
                    VStack(spacing: -2) {
                        Text(snapshot.steps.formatted()).font(.system(.title3, design: .rounded).weight(.bold)).minimumScaleFactor(0.6)
                        Text("of \(snapshot.stepGoal.formatted())").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 92, height: 92)
                Label("\(snapshot.streak)-day streak", systemImage: "flame.fill")
                    .font(.caption.weight(.semibold)).foregroundStyle(snapshot.streak > 0 ? Color.orange : Color.secondary)
            }
            .widgetURL(AppRoute.startWalk.url)
        }
    }
}

// MARK: - Control Center buttons (iOS 18+)

@available(iOS 18.0, *)
struct LogFoodControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.theuncubicle.fitness.logfood") {
            ControlWidgetButton(action: OpenBalanceIntent(.logFood)) {
                Label("Log food", systemImage: "fork.knife")
            }
        }
        .displayName("Log food")
        .description("Open Balance to log food.")
    }
}

@available(iOS 18.0, *)
struct StartWalkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "com.theuncubicle.fitness.startwalk") {
            ControlWidgetButton(action: OpenBalanceIntent(.startWalk)) {
                Label("Start walk", systemImage: "figure.walk")
            }
        }
        .displayName("Start walk")
        .description("Start today's guided walk in Balance.")
    }
}

// MARK: - Live Activity

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { context in
            LiveActivityView(state: context.state, name: context.attributes.name, kind: context.attributes.kind)
                .activityBackgroundTint(BrandColor.phase(context.state.phaseKey))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(context.state.phase, systemImage: context.attributes.kind == "walk" ? "figure.walk" : "dumbbell.fill")
                        .font(.headline).foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    timer(context.state).font(.title2.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.state.detail).font(.caption).lineLimit(2)
                        Spacer()
                        if let steps = context.state.steps { Label(steps.formatted(), systemImage: "shoeprints.fill").font(.caption) }
                        if context.attributes.kind == "workout" {
                            Button(intent: CompleteSetIntent()) {
                                Label("Done set", systemImage: "checkmark").font(.caption.weight(.semibold))
                            }
                            .tint(BrandColor.accent)
                        }
                    }
                    .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: context.attributes.kind == "walk" ? "figure.walk" : "dumbbell.fill")
                    .foregroundStyle(BrandColor.accent)
            } compactTrailing: {
                timer(context.state).monospacedDigit().frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.attributes.kind == "walk" ? "figure.walk" : "dumbbell.fill").foregroundStyle(BrandColor.accent)
            }
        }
    }

    @ViewBuilder
    private func timer(_ s: WorkoutActivityAttributes.ContentState) -> some View {
        if let end = s.endsAt, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
        } else {
            Text(s.startedAt, style: .timer)
        }
    }
}

struct LiveActivityView: View {
    let state: WorkoutActivityAttributes.ContentState
    let name: String
    var kind: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(state.phase.uppercased()).font(.caption.weight(.bold)).tracking(1)
                Spacer()
                Text(name).font(.caption).opacity(0.85)
            }
            HStack(alignment: .firstTextBaseline) {
                Group {
                    if let end = state.endsAt, end > Date() {
                        Text(timerInterval: Date()...end, countsDown: true)
                    } else {
                        Text(state.startedAt, style: .timer)
                    }
                }
                .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
                Spacer()
                if let steps = state.steps {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(steps.formatted()).font(.headline.monospacedDigit())
                        Text("steps").font(.caption2).opacity(0.85)
                    }
                }
            }
            if state.progress > 0 {
                ProgressView(value: state.progress).tint(.white)
            }
            HStack(alignment: .center, spacing: 10) {
                Text(state.detail).font(.caption).opacity(0.9).lineLimit(2)
                if kind == "workout" {
                    Spacer(minLength: 4)
                    Button(intent: CompleteSetIntent()) {
                        Label("Done set", systemImage: "checkmark")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(BrandColor.phase(state.phaseKey))
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(.white, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .foregroundStyle(.white)
        .padding(16)
    }
}


// MARK: - Water

struct WaterTimelineEntry: TimelineEntry {
    let date: Date
    let today: Double
    let goal: Double
}

struct WaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterTimelineEntry { WaterTimelineEntry(date: Date(), today: 40, goal: 64) }
    func getSnapshot(in context: Context, completion: @escaping (WaterTimelineEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : WaterTimelineEntry(date: Date(), today: WaterShare.today, goal: WaterShare.goal))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterTimelineEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400 + 30)
        completion(Timeline(entries: [WaterTimelineEntry(date: now, today: WaterShare.today, goal: WaterShare.goal),
                                      WaterTimelineEntry(date: midnight, today: 0, goal: WaterShare.goal)], policy: .after(midnight)))
    }
}

struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BalanceWater", provider: WaterProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(for: .widget) { BrandColor.card }
        }
        .configurationDisplayName("Water")
        .description("Cups today, with a + Cup button.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct WaterWidgetView: View {
    let entry: WaterTimelineEntry
    @Environment(\.widgetFamily) private var family
    private let blue = Color(red: 0.23, green: 0.56, blue: 0.85)

    var body: some View {
        let cups = Int(entry.today / 8), goal = max(1, Int((entry.goal / 8).rounded()))
        switch family {
        case .accessoryCircular:
            Gauge(value: min(1, entry.today / max(entry.goal, 1))) { Image(systemName: "drop.fill") } currentValueLabel: { Text("\(cups)") }
                .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label("Water", systemImage: "drop.fill").font(.caption2.weight(.semibold))
                Text("\(cups) of \(goal) cups").font(.headline)
                ProgressView(value: min(1, entry.today / max(entry.goal, 1)))
            }
        default:
            VStack(spacing: 6) {
                Label("WATER", systemImage: "drop.fill").font(.caption2.weight(.bold)).foregroundStyle(blue)
                Text("\(cups)/\(goal)").font(.system(size: 30, weight: .bold, design: .rounded))
                Text("cups today").font(.caption2).foregroundStyle(.secondary)
                Button(intent: AddWaterIntent(ounces: 8)) {
                    Text("+ Cup").font(.subheadline.weight(.bold)).frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.borderedProminent)
                .tint(blue)
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center)
        }
    }
}
