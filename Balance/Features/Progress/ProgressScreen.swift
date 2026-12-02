import Charts
import SwiftData
import SwiftUI

struct ProgressScreen: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query(sort: \FoodEntry.day) private var foods: [FoodEntry]
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt) private var workouts: [Workout]
    @State private var range: ChartRange = .threeMonths
    @State private var showWeight = false

    enum ChartRange: String, CaseIterable {
        case month = "1M", threeMonths = "3M", sixMonths = "6M", year = "1Y", all = "All"
        var days: Int? {
            switch self {
            case .month: return 30
            case .threeMonths: return 90
            case .sixMonths: return 182
            case .year: return 365
            case .all: return nil
            }
        }
    }

    private var metric: Bool { profile.usesMetric }
    private var current: Double { weights.last?.kg ?? profile.startWeightKg }
    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.last?.kg) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    weightCard
                    MeasurementsCard(metric: metric)
                    caloriesCard
                    workoutsCard
                    if !weights.isEmpty {
                        NavigationLink { WeightHistoryView(metric: metric) } label: {
                            HStack {
                                Label("All weigh-ins", systemImage: "list.bullet").font(.subheadline.weight(.semibold))
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .card(padding: 16)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
            .screenBackground()
            .navigationTitle("Progress")
            .toolbar { ToolbarItem(placement: .topBarLeading) { ProfileButton(profile: profile) } }
            .sheet(isPresented: $showWeight) {
                LogWeightView(profile: profile, current: current).presentationDetents([.medium])
            }
        }
    }

    // MARK: Weight

    private var weightCard: some View {
        let start = weights.first?.kg ?? profile.startWeightKg
        let change = current - start
        let toGo = profile.goalWeightKg - current
        let cutoff = range.days.map { Date().adding(days: -$0) } ?? .distantPast
        let points = weights.filter { $0.date >= cutoff }
        let values = points.map { Units.weightValue($0.kg, metric: metric) } + [Units.weightValue(profile.goalWeightKg, metric: metric)]
        let lo = (values.min() ?? 0) - 2, hi = (values.max() ?? 1) + 2

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weight").font(.headline)
                Spacer()
                Button("Log", action: { showWeight = true }).buttonStyle(.soft)
            }
            HStack(spacing: 22) {
                StatValue(value: Units.weight(current, metric: metric), caption: "Current")
                StatValue(value: (change > 0 ? "+" : "") + Units.weight(change, metric: metric), caption: "Change")
                StatValue(value: abs(toGo) < 0.2 ? "Goal!" : Units.weight(abs(toGo), metric: metric), caption: "To goal")
            }
            if points.count >= 2 {
                Chart {
                    RuleMark(y: .value("Goal", Units.weightValue(profile.goalWeightKg, metric: metric)))
                        .foregroundStyle(Color.positive.opacity(0.7))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Goal").font(.caption2.weight(.semibold)).foregroundStyle(Color.positive)
                        }
                    ForEach(points) { p in
                        AreaMark(x: .value("Date", p.date), yStart: .value("Base", lo), yEnd: .value("Weight", Units.weightValue(p.kg, metric: metric)))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(LinearGradient(colors: [Color.brand.opacity(0.22), Color.brand.opacity(0)],
                                                            startPoint: .top, endPoint: .bottom))
                        LineMark(x: .value("Date", p.date), y: .value("Weight", Units.weightValue(p.kg, metric: metric)))
                            .interpolationMethod(.monotone)
                            .foregroundStyle(Color.brand)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    }
                }
                .chartYScale(domain: lo...hi)
                .frame(height: 180)
                Picker("Range", selection: $range) {
                    ForEach(ChartRange.allCases, id: \.self) { Text($0.rawValue) }
                }
                .pickerStyle(.segmented)
            } else {
                Text("Log your weight a couple of times to see your trend.")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    // MARK: Calories

    private struct DayTotal: Identifiable {
        let day: Date
        let kcal: Double
        var id: Date { day }
    }

    private var lastWeek: [DayTotal] {
        let today = Date().startOfDay
        return (0..<7).reversed().map { offset in
            let day = today.adding(days: -offset)
            let total = foods.filter { $0.day == day }.reduce(0) { $0 + $1.kcal }
            return DayTotal(day: day, kcal: total)
        }
    }

    private var caloriesCard: some View {
        let days = lastWeek
        let logged = days.filter { $0.kcal > 0 }
        let average = logged.isEmpty ? 0 : logged.reduce(0) { $0 + $1.kcal } / Double(logged.count)
        return VStack(alignment: .leading, spacing: 14) {
            Text("Calories this week").font(.headline)
            HStack(spacing: 22) {
                StatValue(value: average.whole, caption: "Daily average")
                StatValue(value: "\(targets.calories)", caption: "Daily budget")
            }
            Chart {
                ForEach(days) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Calories", d.kcal), width: .ratio(0.55))
                        .foregroundStyle(d.kcal > Double(targets.calories) ? Color.brand.opacity(0.55) : Color.brand)
                        .cornerRadius(5)
                }
                RuleMark(y: .value("Budget", targets.calories))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                }
            }
            .frame(height: 150)
        }
        .card()
    }

    // MARK: Workouts

    private struct WeekCount: Identifiable {
        let week: Date
        let count: Int
        var id: Date { week }
    }

    private var weekly: [WeekCount] {
        let cal = Calendar.current
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
        return (0..<8).reversed().map { offset in
            let start = cal.date(byAdding: .weekOfYear, value: -offset, to: thisWeek) ?? thisWeek
            let end = cal.date(byAdding: .weekOfYear, value: 1, to: start) ?? start
            return WeekCount(week: start, count: workouts.filter { $0.startedAt >= start && $0.startedAt < end }.count)
        }
    }

    private var workoutsCard: some View {
        let weeks = weekly
        return VStack(alignment: .leading, spacing: 14) {
            Text("Workouts").font(.headline)
            HStack(spacing: 22) {
                StatValue(value: "\(weeks.last?.count ?? 0)", caption: "This week")
                StatValue(value: "\(workouts.count)", caption: "All time")
            }
            Chart(weeks) { w in
                BarMark(x: .value("Week", w.week, unit: .weekOfYear), y: .value("Workouts", w.count), width: .ratio(0.55))
                    .foregroundStyle(Color.brand)
                    .cornerRadius(5)
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
            .chartXAxis {
                AxisMarks(values: .stride(by: .weekOfYear, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .frame(height: 130)
        }
        .card()
    }
}

struct WeightHistoryView: View {
    let metric: Bool
    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    var body: some View {
        List {
            ForEach(weights) { w in
                HStack {
                    Text(w.date.formatted(date: .abbreviated, time: .omitted))
                    if w.fromHealth {
                        Image(systemName: "heart.fill").font(.caption2).foregroundStyle(.pink)
                    }
                    Spacer()
                    Text(Units.weight(w.kg, metric: metric)).font(.body.monospacedDigit())
                }
                .listRowBackground(Color.card)
            }
            .onDelete { offsets in
                for i in offsets {
                    HealthManager.shared.deleteWeight(id: weights[i].id)
                    context.delete(weights[i])
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Weigh-ins")
    }
}
