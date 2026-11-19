import Charts
import SwiftData
import SwiftUI

/// The walking home: today's steps, streak, this week's plan, guided walks, challenges and badges.
struct WalkHubView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<StoredDoc> { $0.key == "walking" }) private var docs: [StoredDoc]
    @Query(filter: #Predicate<StoredDoc> { $0.key == "cardioGear" }) private var gearDocs: [StoredDoc]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var launch: WalkProgram?
    @State private var showGoal = false

    private var data: WalkingData {
        docs.first.flatMap { try? JSONDecoder().decode(WalkingData.self, from: $0.data) } ?? WalkingData()
    }
    private var level: ExperienceLevel { profile.assessment?.level ?? .completeBeginner }
    private var gear: CardioGear {
        gearDocs.first.flatMap { try? JSONDecoder().decode(CardioGear.self, from: $0.data) } ?? CardioGear()
    }

    var body: some View {
        let d = data
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                todayCard(d)
                suggestedCard(d)
                weekChart(d)
                SectionTitle(title: "Guided walks and cardio")
                ForEach(WalkPrograms.all(level: level, gear: gear)) { p in programRow(p) }
                NavigationLink { CardioGearView(metric: profile.usesMetric) } label: {
                    Label(gear.machines.isEmpty ? "Add a treadmill, walking pad, bike or rower" : "Edit your cardio machines",
                          systemImage: "figure.walk.treadmill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .card(padding: 14)
                SectionTitle(title: "Challenges")
                ForEach(Walking.monthlyChallenges(d)) { c in challengeRow(c) }
                SectionTitle(title: "Badges")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: 12)], spacing: 14) {
                    ForEach(Badge.allCases) { b in
                        VStack(spacing: 6) {
                            BadgeView(badge: b, earned: d.badges[b.rawValue] != nil, size: 58)
                            Text(b.title).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                            Text(b.detail).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2)
                        }
                    }
                }
                .card()
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
        .navigationTitle("Walking")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { showGoal = true } label: { Image(systemName: "target") }.accessibilityLabel("Step goal")
            }
        }
        .fullScreenCover(item: $launch) { p in
            WalkSessionView(model: WalkSessionModel(program: p, metric: profile.usesMetric,
                                                    bodyWeightKg: weights.first?.kg ?? profile.startWeightKg,
                                                    firstName: profile.name, stepsToday: Walking.steps(on: Date(), data),
                                                    stepGoal: data.stepGoal))
        }
        .sheet(isPresented: $showGoal) {
            StepGoalSheet(goal: data.stepGoal, perWeek: data.walksPerWeek) { goal, perWeek in
                var d = data
                d.stepGoal = goal
                d.walksPerWeek = perWeek
                d.lastGoalReview = Date()
                Walking.save(d, context)
                WidgetSync.update(context)
            }
            .presentationDetents([.medium])
        }
        .task {
            if profile.healthEnabled { _ = await HealthManager.shared.requestAuthorization() }
            await Walking.refreshSteps(context)
            var d = Walking.load(context)
            if !d.configured {
                Walking.setUpPlan(&d, assessment: profile.assessment)
                d.configured = true
                Walking.save(d, context)
            }
            WidgetSync.update(context)
        }
    }

    private func todayCard(_ d: WalkingData) -> some View {
        let steps = Walking.steps(on: Date(), d)
        let streak = Walking.streak(d)
        return HStack(spacing: 18) {
            ZStack {
                ProgressRing(progress: d.stepGoal > 0 ? Double(steps) / Double(d.stepGoal) : 0, lineWidth: 12, tint: .positive)
                VStack(spacing: 0) {
                    Text(steps.formatted()).font(.number(24, weight: .bold)).contentTransition(.numericText())
                    Text("of \(d.stepGoal.formatted())").font(.caption).foregroundStyle(.secondary)
                }
            }
            .frame(width: 118, height: 118)
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill").foregroundStyle(streak > 0 ? Color.orange : Color.secondary)
                        .symbolEffect(.bounce, value: streak)
                    Text("\(streak)-day streak").font(.headline)
                }
                Label("\(Walking.walksThisWeek(d)) of \(d.walksPerWeek) walks this week", systemImage: "calendar").font(.subheadline)
                Text(steps >= d.stepGoal ? "Goal done today. Nice!" : "\((d.stepGoal - steps).formatted()) steps to go")
                    .font(.caption).foregroundStyle(.secondary)
                if !profile.healthEnabled {
                    Text("Connect Apple Health in the Me tab for full step history.").font(.caption2).foregroundStyle(.secondary)
                }
            }
        }
        .card()
    }

    private func suggestedCard(_ d: WalkingData) -> some View {
        let g = gear
        let id = Walking.suggested(d, assessment: profile.assessment, gear: g)
        let p = WalkPrograms.program(id, level: level, gear: g) ?? WalkPrograms.interval(level)
        let phase = p.segments.first(where: { $0.phase != .warmup })?.phase ?? .brisk
        return Button { launch = p } label: {
            VStack(alignment: .leading, spacing: 10) {
                Text("Today's walk").font(.caption.weight(.semibold)).opacity(0.85)
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.name).font(.title2.weight(.bold))
                        Text(p.tagline).font(.subheadline).opacity(0.9).multilineTextAlignment(.leading)
                    }
                    Spacer()
                    Image(systemName: p.symbol).font(.system(size: 34))
                }
                HStack {
                    Label("\(p.minutes) min", systemImage: "clock")
                    Spacer()
                    Text("Start").font(.headline).padding(.horizontal, 18).padding(.vertical, 8)
                        .foregroundStyle(phase.color).background(.white, in: Capsule())
                }
                .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(LinearGradient(colors: [phase.color, phase.color.opacity(0.75)], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private struct DaySteps: Identifiable { let day: Date; let steps: Int; var id: Date { day } }

    private func weekChart(_ d: WalkingData) -> some View {
        let days = (0..<7).reversed().map { DaySteps(day: Date().startOfDay.adding(days: -$0), steps: Walking.steps(on: Date().adding(days: -$0), d)) }
        return VStack(alignment: .leading, spacing: 10) {
            Text("Last 7 days").font(.headline)
            Chart {
                ForEach(days) { x in
                    BarMark(x: .value("Day", x.day, unit: .day), y: .value("Steps", x.steps), width: .ratio(0.55))
                        .foregroundStyle(x.steps >= d.stepGoal ? Color.positive : Color.positive.opacity(0.4))
                        .cornerRadius(5)
                }
                RuleMark(y: .value("Goal", d.stepGoal))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .day)) { _ in AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true) } }
            .frame(height: 140)
        }
        .card()
    }

    private func programRow(_ p: WalkProgram) -> some View {
        let phase = p.segments.first(where: { $0.phase != .warmup })?.phase ?? .brisk
        return Button { launch = p } label: {
            HStack(spacing: 12) {
                Image(systemName: p.symbol).font(.title3).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(phase.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text(p.isOpenEnded ? p.tagline : "\(p.minutes) min · \(p.tagline)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(phase.color)
            }
            .card(padding: 12)
        }
        .buttonStyle(.plain)
    }

    private func challengeRow(_ c: Walking.Challenge) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(c.title).font(.subheadline.weight(.semibold))
                Spacer()
                if c.done { Image(systemName: "trophy.fill").foregroundStyle(.yellow) }
                Text("\(min(c.progress, c.target).formatted()) / \(c.target.formatted())").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            Text(c.detail).font(.caption).foregroundStyle(.secondary)
            ProgressView(value: Double(min(c.progress, c.target)), total: Double(c.target)).tint(c.done ? .yellow : .positive)
        }
        .card(padding: 14)
    }
}

/// A round badge: full color when earned, gray when locked.
struct BadgeView: View {
    let badge: Badge
    let earned: Bool
    var size: CGFloat = 60

    var body: some View {
        ZStack {
            Circle()
                .fill(earned ? AnyShapeStyle(LinearGradient(colors: [Color.orange, Color.accentColor], startPoint: .topLeading, endPoint: .bottomTrailing))
                             : AnyShapeStyle(Color.cardRaised))
            Circle().strokeBorder(earned ? Color.yellow.opacity(0.8) : Color.secondary.opacity(0.25), lineWidth: 3)
            Image(systemName: badge.symbol)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(earned ? Color.white : Color.secondary.opacity(0.6))
        }
        .frame(width: size, height: size)
        .shadow(color: earned ? Color.orange.opacity(0.35) : .clear, radius: 6, y: 3)
    }
}

struct StepGoalSheet: View {
    @State var goal: Int
    @State var perWeek: Int
    var onSave: (Int, Int) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("\(goal.formatted()) steps a day", value: $goal, in: 2000...25000, step: 500)
                    Stepper("\(perWeek) guided walks a week", value: $perWeek, in: 1...7)
                } footer: {
                    Text("Balance nudges your step goal up 500 when you hit it most days of the week, and eases it back if a week was hard.")
                }
            }
            .navigationTitle("Walking goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { onSave(goal, perWeek); dismiss() }.fontWeight(.semibold) }
            }
        }
    }
}

/// Train tab card linking to walking.
struct WalkingCard: View {
    @Bindable var profile: UserProfile
    @Query(filter: #Predicate<StoredDoc> { $0.key == "walking" }) private var docs: [StoredDoc]

    var body: some View {
        let d = docs.first.flatMap { try? JSONDecoder().decode(WalkingData.self, from: $0.data) } ?? WalkingData()
        let steps = Walking.steps(on: Date(), d)
        NavigationLink { WalkHubView(profile: profile) } label: {
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: d.stepGoal > 0 ? Double(steps) / Double(d.stepGoal) : 0, lineWidth: 6, tint: .positive)
                    Image(systemName: "figure.walk").font(.headline).foregroundStyle(Color.positive)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Walking").font(.headline).foregroundStyle(.primary)
                    Text("\(steps.formatted()) steps · \(Walking.streak(d))-day streak · \(Walking.walksThisWeek(d))/\(d.walksPerWeek) walks")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .card(padding: 14)
        }
        .buttonStyle(.plain)
    }
}
