import Charts
import SwiftData
import SwiftUI

/// Demo animation, how-to steps and her history for one exercise.
struct ExerciseDetailView: View {
    let exercise: ExerciseInfo
    var metric: Bool
    var showsHistory: Bool
    /// Opened mid-workout: lead with a few short cues and tuck the full write-up away.
    var duringWorkout = false
    @State private var showFull = false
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
                    FlowChips(items: exercise.primary.map { $0.capitalized }, tint: Color.brand)
                    if !exercise.secondary.isEmpty {
                        FlowChips(items: exercise.secondary.map { $0.capitalized }, tint: .secondary)
                    }
                    HStack(spacing: 6) {
                        Chip(text: exercise.equipmentLabel)
                        if !exercise.level.isEmpty { Chip(text: exercise.level.capitalized) }
                        if exercise.needsPartner { Chip(text: "Needs a partner") }
                    }
                    if exercise.needsPartner {
                        Label("This one is done with a partner helping, as in the photos. Ask someone to assist, or pick a solo version.",
                              systemImage: "person.2").font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if duringWorkout {
                    let cues = Self.cues(for: exercise)
                    if !cues.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Quick cues").font(.headline)
                            ForEach(cues, id: \.self) { cue in
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Circle().fill(Color.brand).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                                    Text(cue).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .card()
                    }
                    if !showFull { ExerciseQuickSafety(exercise: exercise) }
                    Button {
                        withAnimation(.snappy) { showFull.toggle() }
                    } label: {
                        Label(showFull ? "Hide full instructions" : "Show full instructions",
                              systemImage: showFull ? "chevron.up" : "chevron.down")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                }
                if !duringWorkout || showFull {
                    fullDetails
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

    @ViewBuilder private var fullDetails: some View {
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
                            .foregroundStyle(Color.brand)
                            .frame(width: 24, height: 24)
                            .background(Color.brand.opacity(0.12), in: Circle())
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
        if exercise.frames > 0 {
            NavigationLink { CreditsView() } label: {
                HStack {
                    Text("Demo photos: Free Exercise DB (public domain)").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("All credits").font(.caption.weight(.semibold)).foregroundStyle(Color.brand)
                    Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Color.brand)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
        }
    }

    /// A handful of one-line cues: set up, position, the main movement and the top mistake to avoid.
    static func cues(for exercise: ExerciseInfo) -> [String] {
        func first(_ text: String) -> String? {
            let sentences = text.replacingOccurrences(of: "\n", with: " ")
                .split(whereSeparator: { ".!?".contains($0) })
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            return sentences.first { s in
                let l = s.lowercased()
                return !l.hasPrefix("tip") && !l.contains("starting position") && !l.hasPrefix("repeat") && s.count > 3
            }.map { $0 + "." }
        }
        var out: [String] = []
        let coach = CoachLibrary.shared.exercise(exercise.id)
        if let c = coach {
            out += [first(c.setup), first(c.position)].compactMap { $0 }
        }
        out += exercise.steps.prefix(3).compactMap(first)
        if let mistake = coach?.mistakes.first { out.append("Avoid: \(mistake)") }
        var seen = Set<String>()
        return Array(out.filter { seen.insert($0.lowercased()).inserted }.prefix(6))
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your progress").font(.headline)
                Spacer()
                if let best = sessions.map(\.best).max(by: { oneRepMax($0) < oneRepMax($1) }) {
                    Text("Best: \(Units.weight(best.weightKg, metric: metric)) × \(best.reps)")
                        .font(.caption.weight(.semibold)).foregroundStyle(Color.brand)
                }
            }
            Chart(sessions, id: \.date) { s in
                LineMark(x: .value("Date", s.date), y: .value("Est. 1 rep max", Units.weightValue(oneRepMax(s.best), metric: metric)))
                    .interpolationMethod(.monotone)
                    .foregroundStyle(Color.brand)
                PointMark(x: .value("Date", s.date), y: .value("Est. 1 rep max", Units.weightValue(oneRepMax(s.best), metric: metric)))
                    .foregroundStyle(Color.brand)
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
