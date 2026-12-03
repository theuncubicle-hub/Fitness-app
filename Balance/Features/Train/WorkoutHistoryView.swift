import SwiftData
import SwiftUI

/// Every workout in one list: lifting, plus walks, runs and rides from Balance and Apple Health.
struct WorkoutHistoryView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Workout> { $0.endedAt != nil }, sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @State private var filter = 0
    @State private var health: [HealthManager.CardioItem] = []
    @State private var walks: [WalkSession] = []

    private enum Item: Identifiable {
        case workout(Workout, cardio: Bool)
        case walk(WalkSession)
        case health(HealthManager.CardioItem)
        var id: String {
            switch self {
            case .workout(let w, _): return "w-\(w.id)"
            case .walk(let s): return "s-\(s.id)"
            case .health(let h): return "h-\(h.id)"
            }
        }
        var date: Date {
            switch self {
            case .workout(let w, _): return w.startedAt
            case .walk(let s): return s.date
            case .health(let h): return h.start
            }
        }
        var isCardio: Bool {
            switch self {
            case .workout(_, let c): return c
            default: return true
            }
        }
        var distanceM: Double {
            switch self {
            case .walk(let s): return s.distanceM
            case .health(let h): return h.distanceM
            case .workout(let w, _): return w.exercises.flatMap(\.sets).filter(\.isDone).reduce(0) { $0 + $1.distanceMeters }
            }
        }
    }

    private var items: [Item] {
        var all: [Item] = workouts.map { w in
            let cardio = !w.exercises.isEmpty && w.exercises.allSatisfy { ActivityCatalog.isTimeBased(ExerciseLibrary.shared.exercise($0.exerciseID)) }
            return .workout(w, cardio: cardio)
        }
        all += walks.map { .walk($0) }
        all += health.map { .health($0) }
        all.sort { $0.date > $1.date }
        switch filter {
        case 1: return all.filter { !$0.isCardio }
        case 2: return all.filter(\.isCardio)
        default: return all
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Show", selection: $filter) {
                    Text("All").tag(0)
                    Text("Strength").tag(1)
                    Text("Cardio").tag(2)
                }
                .pickerStyle(.segmented)
                summary
                NavigationLink { PersonalRecordsView(metric: profile.usesMetric) } label: {
                    HStack {
                        Label("Personal records", systemImage: "trophy.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.orange)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .card(padding: 14)
                }
                .buttonStyle(.plain)
                if items.isEmpty {
                    EmptyStateView(symbol: "clock.arrow.circlepath", title: "Nothing here yet",
                                   message: filter == 2 ? "Walks, runs and rides from Balance and Apple Health show up here." : "Finished workouts show up here.")
                }
                ForEach(items) { item in row(item) }
                Text("Cardio includes walks from Balance and workouts other apps or your Watch saved to Apple Health.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("History")
        .task {
            walks = Walking.load(context).sessions
            health = await HealthManager.shared.recentCardio()
        }
    }

    private var summary: some View {
        let month = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
        let recent = items.filter { $0.date >= month }
        let strength = recent.filter { !$0.isCardio }.count
        let cardio = recent.filter(\.isCardio).count
        let dist = recent.reduce(0) { $0 + $1.distanceM }
        return HStack {
            stat("\(strength)", "strength")
            stat("\(cardio)", "cardio")
            stat(profile.usesMetric ? "\((dist / 1000).formatted(.number.precision(.fractionLength(1)))) km" : "\((dist / 1609.34).formatted(.number.precision(.fractionLength(1)))) mi", "moved")
        }
        .card(padding: 12)
        .overlay(alignment: .topTrailing) { Text("Last 30 days").font(.caption2).foregroundStyle(.tertiary).padding(8) }
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) { Text(v).font(.headline); Text(l).font(.caption2).foregroundStyle(.secondary) }.frame(maxWidth: .infinity)
    }

    @ViewBuilder private func row(_ item: Item) -> some View {
        switch item {
        case .workout(let w, _):
            NavigationLink { WorkoutDetailView(workout: w, profile: profile) } label: {
                WorkoutSummaryRow(workout: w, metric: profile.usesMetric)
            }
            .buttonStyle(.plain)
        case .walk(let s):
            cardioRow(symbol: "figure.walk", title: s.name, date: s.date,
                      detail: [distance(s.distanceM), "\(Int(s.minutes)) min", s.steps > 0 ? "\(s.steps.formatted()) steps" : nil].compactMap { $0 }.joined(separator: " · "))
        case .health(let h):
            cardioRow(symbol: h.symbol, title: h.name, date: h.start,
                      detail: [h.distanceM > 0 ? distance(h.distanceM) : nil, "\(Int(h.minutes)) min", h.kcal > 0 ? "\(Int(h.kcal)) cal" : nil].compactMap { $0 }.joined(separator: " · "))
        }
    }

    private func distance(_ m: Double) -> String {
        profile.usesMetric ? "\((m / 1000).formatted(.number.precision(.fractionLength(1)))) km" : "\((m / 1609.34).formatted(.number.precision(.fractionLength(1)))) mi"
    }

    private func cardioRow(symbol: String, title: String, date: Date, detail: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Color.positive).frame(width: 36, height: 36)
                .background(Color.positive.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text("\(date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(detail)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .card(padding: 14)
    }
}
