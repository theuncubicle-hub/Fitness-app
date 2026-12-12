import SwiftData
import SwiftUI

/// The Coach tab: plan, insights, meal ideas, health guidance and chat.
struct CoachView: View {
    @Bindable var profile: UserProfile
    var inSheet = false
    @Environment(\.dismiss) private var dismissCoach
    @Environment(\.modelContext) private var context
    @Query(sort: \Workout.startedAt, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var todayFood: [FoodEntry]
    @State private var showAssessment = false
    @State private var chatTopic: ChatTopic?
    @State private var planDay: PlanDay?
    @State private var meal: MealIdea?

    init(profile: UserProfile, inSheet: Bool = false) {
        self.profile = profile
        self.inSheet = inSheet
        let start = Date().startOfDay
        let end = start.adding(days: 1)
        _todayFood = Query(filter: #Predicate<FoodEntry> { $0.day >= start && $0.day < end })
    }

    private var targets: DailyTargets { DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg) }
    private var eaten: Double { todayFood.reduce(0) { $0 + $1.kcal } }
    private var protein: Double { todayFood.reduce(0) { $0 + $1.protein } }

    var body: some View {
        NavigationStack {
            PlanReader { plan in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if profile.assessment == nil {
                            assessmentPrompt
                        } else {
                            if let plan { todayCard(plan) }
                            insightsSection(plan)
                        }
                        askCard
                        mealSection
                        guidanceSection
                        if let plan, !plan.notes.isEmpty { notesSection(plan) }
                    }
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
            }
            .screenBackground()
            .navigationTitle("Coach")
            .toolbar {
                if inSheet {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismissCoach() }.fontWeight(.semibold) }
                }
            }
            .fullScreenCover(isPresented: $showAssessment) { AssessmentFlow(profile: profile) }
            .sheet(item: $chatTopic) { topic in
                CoachChatView(profile: profile, focus: topic.exercise, starter: topic.question)
            }
            .navigationDestination(item: $planDay) { day in PlanDayView(day: day, profile: profile) }
            .sheet(item: $meal) { m in NavigationStack { MealIdeaView(meal: m) } }
        }
    }

    private var assessmentPrompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "sparkles").font(.title).foregroundStyle(Color.brand)
            Text("Let's build your plan").font(.title2.weight(.bold))
            Text("Answer a few questions about your experience, equipment, schedule and health. Balance will build a workout plan with starting weights, show you how to do every exercise, and tailor your nutrition. About 5 minutes.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Start my assessment") { showAssessment = true }.buttonStyle(.primary)
        }
        .card(padding: 20)
    }

    private func todayCard(_ plan: TrainingPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Today").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            if let day = plan.nextDay {
                let didToday = workouts.contains { $0.endedAt != nil && $0.startedAt.isToday }
                Text(didToday ? "Nice work today" : "Up next: \(day.name)").font(.title3.weight(.bold))
                Text(didToday ? "Finish with the cool-down, eat some protein, and rest up. Next time: \(day.name)." : day.why)
                    .font(.subheadline).foregroundStyle(.secondary)
                Button(didToday ? "See \(day.name)" : "View today's workout") { planDay = day }.buttonStyle(.soft)
            }
        }
        .card()
    }

    @ViewBuilder
    private func insightsSection(_ plan: TrainingPlan?) -> some View {
        let insights = Coach.insights(plan: plan, workouts: Array(workouts.prefix(30)), todayProtein: protein, proteinTarget: targets.proteinG)
        ForEach(insights) { i in
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: i.symbol).foregroundStyle(Color.brand)
                    .frame(width: 34, height: 34).background(Color.brand.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(i.title).font(.subheadline.weight(.semibold))
                    Text(i.body).font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .card(padding: 14)
        }
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Ask your coach").font(.headline)
                Spacer()
                Image(systemName: "lock.fill").font(.caption).foregroundStyle(.secondary)
            }
            Text("Private: answers are created on your iPhone.").font(.caption).foregroundStyle(.secondary)
            FlowLayout(spacing: 8) {
                ForEach(["What should I do today?", "How do I choose a starting weight?", "What should I eat tonight?",
                         "I'm sore. Should I still work out?", "What are sets and reps?"], id: \.self) { q in
                    Button { chatTopic = ChatTopic(question: q, exercise: nil) } label: {
                        Text(q).font(.subheadline).padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(Color.primary)
                            .background(Color.cardRaised, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Button { chatTopic = ChatTopic(question: nil, exercise: nil) } label: {
                Label("Open chat", systemImage: "bubble.left.and.bubble.right").frame(maxWidth: .infinity)
            }
            .buttonStyle(.soft)
        }
        .card()
    }

    @ViewBuilder
    private var mealSection: some View {
        let mealsLeft = Meal.allCases.filter { m in m != .snacks && !todayFood.contains(where: { e in e.meal == m }) }.count
        let result = NutritionCoach.suggestions(remainingKcal: Double(targets.calories) - eaten, proteinLeft: Double(targets.proteinG) - protein,
                                                meal: Meal.now, mealsLeft: max(1, mealsLeft), assessment: profile.assessment)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Meal ideas").font(.headline)
                Spacer()
                NavigationLink("Meal plan") { MealPlanView(profile: profile) }.font(.subheadline.weight(.semibold))
            }
            Text(result.headline).font(.subheadline).foregroundStyle(.secondary)
            ForEach(result.items) { s in
                Button { meal = s.meal } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.meal.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text(s.reason).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            NavigationLink { NutritionExplainView(profile: profile) } label: {
                Label("How your targets work", systemImage: "info.circle").font(.subheadline)
            }
        }
        .card()
    }

    @ViewBuilder
    private var guidanceSection: some View {
        ForEach(HealthGuidance.cards(for: profile.assessment, age: profile.age)) { card in
            VStack(alignment: .leading, spacing: 8) {
                Label(card.title, systemImage: card.symbol).font(.headline)
                ForEach(card.points, id: \.self) { p in
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Color.brand).frame(width: 5, height: 5).padding(.top, 7)
                        Text(p).font(.subheadline)
                    }
                }
                if let note = card.note {
                    Text(note).font(.caption).foregroundStyle(.secondary).padding(.top, 2)
                }
            }
            .card()
        }
    }

    private func notesSection(_ plan: TrainingPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Coach notes").font(.headline)
            ForEach(plan.notes.prefix(6)) { n in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(n.title).font(.subheadline.weight(.semibold))
                        Spacer()
                        Text(n.date.formatted(.relative(presentation: .named))).font(.caption2).foregroundStyle(.secondary)
                    }
                    Text(n.body).font(.subheadline).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .card()
    }
}

struct ChatTopic: Identifiable {
    let id = UUID()
    let question: String?
    let exercise: ExerciseInfo?
    /// What she's doing with this exercise right now (sets, reps, each side).
    var detail: String? = nil
}

