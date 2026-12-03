import SwiftData
import SwiftUI

/// Shown after a workout: what she did, what the coach learned, and a cool-down.
struct WorkoutDoneView: View {
    let summary: WorkoutSummary
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var cooldown: FlexibilityView.SessionLaunch?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(Color.positive)
                        Text("Workout done").font(.title.weight(.bold))
                        Text(summary.name).foregroundStyle(.secondary)
                    }
                    HStack(spacing: 22) {
                        StatValue(value: summary.duration.shortDuration, caption: "Time")
                        StatValue(value: "\(summary.sets)", caption: "Sets")
                        StatValue(value: Units.weight(summary.volumeKg, metric: profile.usesMetric, decimals: 0), caption: "Volume")
                    }
                    .card()
                    if !summary.records.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(summary.records.count == 1 ? "New personal record" : "\(summary.records.count) new personal records", systemImage: "trophy.fill")
                                .font(.headline).foregroundStyle(.orange)
                            ForEach(summary.records, id: \.self) { Text($0).font(.subheadline) }
                        }
                        .card()
                    }
                    if !summary.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Label("Coach notes", systemImage: "sparkles").font(.headline)
                            ForEach(summary.notes) { n in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(n.title).font(.subheadline.weight(.semibold))
                                    Text(n.body).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .card()
                    } else if !summary.planDayID.isEmpty {
                        Text("Keep the same weights next time and aim for the top of each rep range. When you hit it on every set, the coach will move you up.")
                            .font(.subheadline).card()
                    }
                    Button {
                        cooldown = .init(title: "Cool-down", steps: GuidedStep.steps(for: coolDownMoves()))
                    } label: {
                        Label("Cool down (about 4 min)", systemImage: "wind").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.primary)
                    Text("Eat a meal with protein in the next few hours to help your muscles recover.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(Metrics.gutter)
            }
            .screenBackground()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .fullScreenCover(item: $cooldown) { s in GuidedSessionView(title: s.title, steps: s.steps) }
        }
    }

    private func coolDownMoves() -> [FlexMove] {
        let input = Coach.input(profile: profile, context: context)
        if let plan = Coach.plan(in: context), let day = plan.days.first(where: { $0.id == summary.planDayID }) {
            return ProgramEngine.coolDown(for: day, input: input)
        }
        return ProgramEngine.filterMoves(["hamstring-stretch", "standing-hip-flexors", "chest-and-front-of-shoulder-stretch",
                                          "upper-back-stretch", "box-breathing"], input: input)
    }
}
