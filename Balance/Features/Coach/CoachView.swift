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
}

/// Chat with the on-device coach.
struct CoachChatView: View {
    @Bindable var profile: UserProfile
    var focus: ExerciseInfo?
    var starter: String?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var chat = CoachChat()
    @State private var draft = ""
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if let note = chat.status.explanation {
                            Label(note, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary).card(padding: 12)
                        }
                        if chat.messages.isEmpty {
                            Text(focus.map { "Ask anything about \($0.name): setup, weight, form or swaps." } ?? "Ask about workouts, exercises, food or recovery.")
                                .font(.subheadline).foregroundStyle(.secondary).padding(.top, 8)
                        }
                        ForEach(chat.messages) { m in bubble(m).id(m.id) }
                        if chat.isThinking {
                            HStack(spacing: 8) { ProgressView(); Text("Thinking…").font(.subheadline).foregroundStyle(.secondary) }
                                .id("thinking")
                        }
                    }
                    .padding(Metrics.gutter)
                }
                .onChange(of: chat.messages.count) { _, _ in
                    withAnimation { proxy.scrollTo(chat.messages.last?.id, anchor: .bottom) }
                }
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle(focus?.name ?? "Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .task { await setUp() }
    }

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Ask your coach", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($typing)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                let text = draft
                draft = ""
                Task { await chat.send(text) }
            } label: {
                Image(systemName: "arrow.up").font(.headline).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(draft.trimmingCharacters(in: .whitespaces).isEmpty ? Color.secondary.opacity(0.4) : Color.brand, in: Circle())
            }
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || chat.isThinking)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.bar)
    }

    private func bubble(_ m: ChatMessage) -> some View {
        HStack {
            if m.fromUser { Spacer(minLength: 40) }
            Text(m.text)
                .font(.subheadline)
                .textSelection(.enabled)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .foregroundStyle(m.fromUser ? Color.white : Color.primary)
                .background(m.fromUser ? Color.brand : Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            if !m.fromUser { Spacer(minLength: 40) }
        }
    }

    private func setUp() async {
        guard chat.messages.isEmpty else { return }
        let input = Coach.input(profile: profile, context: context)
        let plan = Coach.plan(in: context)
        let targets = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        let start = Date().startOfDay
        let end = start.adding(days: 1)
        let food = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= start && $0.day < end }))) ?? []
        let eaten = food.reduce(0) { $0 + $1.kcal }
        let protein = food.reduce(0) { $0 + $1.protein }
        let mealsLeft = Meal.allCases.filter { m in m != .snacks && !food.contains { $0.meal == m } }.count
        let suggestions = NutritionCoach.suggestions(remainingKcal: Double(targets.calories) - eaten, proteinLeft: Double(targets.proteinG) - protein,
                                                     meal: Meal.now, mealsLeft: max(1, mealsLeft), assessment: input.assessment).items
        chat.reset(context: CoachContext.summary(profile: profile, input: input, plan: plan, targets: targets,
                                                 eatenKcal: eaten, eatenProtein: protein, focusExercise: focus))
        let focusExercise = focus
        chat.fallback = { question in
            CoachContext.fallbackAnswer(question, input: input, plan: plan, focus: focusExercise, suggestions: suggestions)
        }
        if let starter { await chat.send(starter) } else { typing = true }
    }
}
