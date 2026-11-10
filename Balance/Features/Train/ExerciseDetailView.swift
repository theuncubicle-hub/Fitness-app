import Charts
import SwiftData
import SwiftUI

/// Demo animation, how-to steps and her history for one exercise.
struct ExerciseDetailView: View {
    let exercise: ExerciseInfo
    var metric: Bool
    var showsHistory: Bool
    @Environment(\.modelContext) private var context
    @State private var sessions: [(date: Date, best: WorkoutSet, volume: Double)] = []
    @Query private var profiles: [UserProfile]
    @State private var chatTopic: ChatTopic?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ExerciseAnimation(exercise: exercise, cornerRadius: Metrics.corner)
                    .aspectRatio(4 / 3, contentMode: .fit)

                VStack(alignment: .leading, spacing: 8) {
                    Text(exercise.name).font(.title2.weight(.semibold))
                    FlowChips(items: exercise.primary.map { $0.capitalized }, tint: .accentColor)
                    if !exercise.secondary.isEmpty {
                        FlowChips(items: exercise.secondary.map { $0.capitalized }, tint: .secondary)
                    }
                    HStack(spacing: 6) {
                        Chip(text: exercise.equipmentLabel)
                        if !exercise.level.isEmpty { Chip(text: exercise.level.capitalized) }
                    }
                }

                if let profile = profiles.first {
                    ExerciseCoachSections(exercise: exercise, profile: profile, part: .before)
                }

                if showsHistory && !sessions.isEmpty { historySection }

                if !exercise.steps.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("How to").font(.headline)
                        ForEach(Array(exercise.steps.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 12) {
                                Text("\(i + 1)")
                                    .font(.number(13, weight: .bold))
                                    .foregroundStyle(Color.accentColor)
                                    .frame(width: 24, height: 24)
                                    .background(Color.accentColor.opacity(0.12), in: Circle())
                                Text(step).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .card()
                }

                if let profile = profiles.first {
                    ExerciseCoachSections(exercise: exercise, profile: profile, part: .after)
                    Button { chatTopic = ChatTopic(question: nil, exercise: exercise) } label: {
                        Label("Ask the coach about this exercise", systemImage: "bubble.left.and.bubble.right").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .task { if showsHistory { loadHistory() } }
        .sheet(item: $chatTopic) { t in
            if let profile = profiles.first { CoachChatView(profile: profile, focus: t.exercise, starter: t.question) }
        }
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your progress").font(.headline)
                Spacer()
                if let best = sessions.map(\.best).max(by: { oneRepMax($0) < oneRepMax($1) }) {
                    Text("Best: \(Units.weight(best.weightKg, metric: metric)) × \(best.reps)")
                        .font(.caption.weight(.semibold)).foregroundStyle(Color.accentColor)
                }
            }
            Chart(sessions, id: \.date) { s in
                LineMark(x: .value("Date", s.date), y: .value("Est. 1 rep max", Units.weightValue(oneRepMax(s.best), metric: metric)))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.accentColor)
                PointMark(x: .value("Date", s.date), y: .value("Est. 1 rep max", Units.weightValue(oneRepMax(s.best), metric: metric)))
                    .foregroundStyle(Color.accentColor)
            }
            .chartYAxisLabel("Est. 1-rep max (\(Units.weightUnit(metric: metric)))")
            .frame(height: 160)
            ForEach(sessions.prefix(5), id: \.date) { s in
                HStack {
                    Text(s.date.formatted(.dateTime.month(.abbreviated).day())).font(.subheadline)
                    Spacer()
                    Text("\(Units.weight(s.best.weightKg, metric: metric)) × \(s.best.reps)").font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }

    private func oneRepMax(_ set: WorkoutSet) -> Double {
        set.weightKg * (1 + Double(set.reps) / 30)
    }

    private func loadHistory() {
        let id = exercise.id
        let found = (try? context.fetch(FetchDescriptor<WorkoutExercise>(predicate: #Predicate { $0.exerciseID == id }))) ?? []
        sessions = found.compactMap { we in
            guard let w = we.workout, w.endedAt != nil else { return nil }
            let done = we.sets.filter(\.isDone)
            guard let best = done.max(by: { oneRepMax($0) < oneRepMax($1) }) else { return nil }
            return (w.startedAt, best, done.reduce(0) { $0 + $1.weightKg * Double($1.reps) })
        }
        .sorted { $0.date > $1.date }
    }
}

struct FlowChips: View {
    var items: [String]
    var tint: Color
    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.self) { Chip(text: $0, tint: tint) }
        }
    }
}
