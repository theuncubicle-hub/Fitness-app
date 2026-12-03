import SwiftData
import SwiftUI

/// Personal records: heaviest weight, most reps and best estimated 1-rep max for each exercise.
enum PersonalRecords {
    struct Best {
        var weightKg: Double = 0
        var reps: Int = 0
        var repsAtWeight: [Double: Int] = [:]
        var e1rm: Double = 0
        var date: Date?
    }

    enum Kind: String { case heaviest, mostReps, e1rm }

    /// Estimated 1-rep max (Epley), only for sets of 12 reps or fewer.
    static func e1rm(_ kg: Double, _ reps: Int) -> Double { reps > 0 && reps <= 12 && kg > 0 ? kg * (1 + Double(reps) / 30) : 0 }

    static func best(for exerciseID: String, excluding workout: Workout?, in context: ModelContext) -> Best {
        let sets = (try? context.fetch(FetchDescriptor<WorkoutSet>(predicate: #Predicate { $0.isDone }))) ?? []
        var b = Best()
        for s in sets {
            guard let ex = s.exercise, ex.exerciseID == exerciseID, let w = ex.workout, w.endedAt != nil, w !== workout,
                  s.kind != .warmup else { continue }
            b.weightKg = max(b.weightKg, s.weightKg)
            b.reps = max(b.reps, s.reps)
            b.repsAtWeight[s.weightKg] = max(b.repsAtWeight[s.weightKg] ?? 0, s.reps)
            b.e1rm = max(b.e1rm, e1rm(s.weightKg, s.reps))
        }
        return b
    }

    /// What record a just-finished set beats, if any. First-ever sessions don't count as records.
    static func record(for set: WorkoutSet, beating b: Best) -> Kind? {
        guard set.isDone, set.kind != .warmup, b.reps > 0 || b.weightKg > 0 else { return nil }
        if set.weightKg > 0 && set.weightKg > b.weightKg { return .heaviest }
        if set.weightKg == 0 && set.reps > b.reps { return .mostReps }
        if set.weightKg > 0, set.reps > (b.repsAtWeight[set.weightKg] ?? .max) { return .mostReps }
        if e1rm(set.weightKg, set.reps) > b.e1rm + 0.5 && b.e1rm > 0 { return .e1rm }
        return nil
    }

    static func label(_ k: Kind) -> String {
        switch k {
        case .heaviest: return "New record: heaviest weight"
        case .mostReps: return "New record: most reps"
        case .e1rm: return "New record: best estimated max"
        }
    }

    /// Records set in a finished workout, for the summary.
    static func records(in workout: Workout, metric: Bool, context: ModelContext) -> [String] {
        var out: [String] = []
        for ex in workout.orderedExercises {
            let b = best(for: ex.exerciseID, excluding: workout, in: context)
            var found: (Kind, WorkoutSet)?
            for s in ex.orderedSets {
                if let k = record(for: s, beating: b) {
                    if found == nil || (k == .heaviest && found!.0 != .heaviest) { found = (k, s) }
                }
            }
            if let (k, s) = found {
                let what = k == .heaviest ? "heaviest" : k == .mostReps ? "most reps" : "best estimated max"
                let value = s.weightKg > 0 ? "\(Units.liftValue(s.weightKg, metric: metric).clean) \(Units.weightUnit(metric: metric)) × \(s.reps)" : "\(s.reps) reps"
                out.append("\(ex.name) · \(what): \(value)")
            }
        }
        return out
    }
}

/// Every exercise's records with a progress line.
struct PersonalRecordsView: View {
    let metric: Bool
    @Query(filter: #Predicate<WorkoutSet> { $0.isDone }) private var sets: [WorkoutSet]

    private struct Row: Identifiable {
        let id: String
        let name: String
        let heaviest: (Double, Int, Date)?
        let mostReps: (Double, Int, Date)?
        let e1rm: (Double, Date)?
        let trend: [Double]
    }

    private var rows: [Row] {
        var groups: [String: [(WorkoutSet, Date, String)]] = [:]
        for s in sets {
            guard let ex = s.exercise, let w = ex.workout, w.endedAt != nil, s.kind != .warmup else { continue }
            groups[ex.exerciseID, default: []].append((s, w.startedAt, ex.name))
        }
        return groups.compactMap { id, list -> Row? in
            guard let name = list.first?.2 else { return nil }
            let heavy = list.filter { $0.0.weightKg > 0 }.max { ($0.0.weightKg, $0.0.reps) < ($1.0.weightKg, $1.0.reps) }
            let reps = list.max { $0.0.reps < $1.0.reps }
            let best = list.map { (PersonalRecords.e1rm($0.0.weightKg, $0.0.reps), $0.1) }.max { $0.0 < $1.0 }
            // Best set per workout day, oldest first.
            let byDay = Dictionary(grouping: list) { Calendar.current.startOfDay(for: $0.1) }
            let trend = byDay.keys.sorted().map { d in byDay[d]!.map { $0.0.weightKg > 0 ? PersonalRecords.e1rm($0.0.weightKg, $0.0.reps) : Double($0.0.reps) }.max() ?? 0 }
            return Row(id: id, name: name,
                       heaviest: heavy.map { ($0.0.weightKg, $0.0.reps, $0.1) },
                       mostReps: reps.map { ($0.0.weightKg, $0.0.reps, $0.1) },
                       e1rm: best.flatMap { $0.0 > 0 ? $0 : nil },
                       trend: trend)
        }
        .sorted { $0.name < $1.name }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if rows.isEmpty {
                    EmptyStateView(symbol: "trophy", title: "No records yet", message: "Finish a workout and your best lifts show up here.")
                }
                ForEach(rows) { r in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(r.name).font(.headline)
                        if let h = r.heaviest { line("Heaviest", "\(w(h.0)) × \(h.1)", h.2) }
                        if let m = r.mostReps { line("Most reps", m.0 > 0 ? "\(w(m.0)) × \(m.1)" : "\(m.1) reps", m.2) }
                        if let e = r.e1rm { line("Best est. 1-rep max", w(e.0), e.1) }
                        if r.trend.count > 1 { Sparkline(values: r.trend).frame(height: 40).padding(.top, 4) }
                    }
                    .card()
                }
                Text("Estimated 1-rep max uses a standard formula from sets of 12 reps or fewer. It's a guide, not a target to test.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Personal records")
    }

    private func w(_ kg: Double) -> String { "\(Units.liftValue(kg, metric: metric).clean) \(Units.weightUnit(metric: metric))" }

    private func line(_ label: String, _ value: String, _ date: Date) -> some View {
        HStack {
            Text(label).font(.subheadline)
            Spacer()
            Text(value).font(.subheadline.weight(.semibold))
            Text(date.formatted(.dateTime.month(.abbreviated).day())).font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// A small line chart.
struct Sparkline: View {
    let values: [Double]
    var body: some View {
        GeometryReader { g in
            let lo = values.min() ?? 0, hi = values.max() ?? 1
            let span = max(hi - lo, 0.001)
            Path { p in
                for (i, v) in values.enumerated() {
                    let x = g.size.width * CGFloat(i) / CGFloat(max(values.count - 1, 1))
                    let y = g.size.height * (1 - CGFloat((v - lo) / span)) * 0.85 + g.size.height * 0.075
                    if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            .stroke(Color.brand, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
