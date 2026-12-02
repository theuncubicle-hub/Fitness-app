import SwiftUI
import WidgetKit

// Water complications for the watch face. The Balance Watch app writes today's total to the shared
// app group whenever it changes; these read it.

private enum WatchWater {
    static var defaults: UserDefaults { UserDefaults(suiteName: "group.com.theuncubicle.fitness") ?? .standard }
    static var today: Double {
        let date = Date(timeIntervalSince1970: defaults.double(forKey: "watchWaterDate"))
        return Calendar.current.isDateInToday(date) ? defaults.double(forKey: "watchWaterOz") : 0
    }
    static var goal: Double { let g = defaults.double(forKey: "watchWaterGoal"); return g > 0 ? g : 64 }
}

struct WaterComplicationEntry: TimelineEntry {
    let date: Date
    let today: Double
    let goal: Double
    var cups: Int { Int(today / 8) }
    var goalCups: Int { max(1, Int((goal / 8).rounded())) }
    var progress: Double { min(1, today / max(goal, 1)) }
}

struct WaterComplicationProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterComplicationEntry { WaterComplicationEntry(date: Date(), today: 40, goal: 64) }
    func getSnapshot(in context: Context, completion: @escaping (WaterComplicationEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : WaterComplicationEntry(date: Date(), today: WatchWater.today, goal: WatchWater.goal))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterComplicationEntry>) -> Void) {
        let now = Date()
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400 + 30)
        completion(Timeline(entries: [WaterComplicationEntry(date: now, today: WatchWater.today, goal: WatchWater.goal),
                                      WaterComplicationEntry(date: midnight, today: 0, goal: WatchWater.goal)],
                            policy: .after(min(midnight, now.addingTimeInterval(30 * 60)))))
    }
}

struct WaterComplicationView: View {
    let entry: WaterComplicationEntry
    @Environment(\.widgetFamily) private var family
    private let blue = Color(red: 0.36, green: 0.66, blue: 0.95)

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: entry.progress) {
                Image(systemName: "drop.fill")
            } currentValueLabel: {
                Text("\(entry.cups)")
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(blue)
        case .accessoryCorner:
            Image(systemName: "drop.fill")
                .font(.title3)
                .foregroundStyle(blue)
                .widgetLabel {
                    Gauge(value: entry.progress) { Text("Water") } currentValueLabel: { Text("\(entry.cups)") }
                        .tint(blue)
                }
        case .accessoryInline:
            Label("\(Int(entry.today)) / \(Int(entry.goal)) oz", systemImage: "drop.fill")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Label("Water", systemImage: "drop.fill").font(.caption2.weight(.semibold)).foregroundStyle(blue)
                Text("\(entry.cups) of \(entry.goalCups) cups").font(.headline)
                ProgressView(value: entry.progress).tint(blue)
            }
        }
    }
}

struct WaterComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BalanceWatchWater", provider: WaterComplicationProvider()) { entry in
            WaterComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("Water")
        .description("Cups of water today. Tap to add 8 oz.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryCorner, .accessoryInline])
    }
}

@main
struct BalanceWatchWidgets: WidgetBundle {
    var body: some Widget {
        WaterComplication()
    }
}
