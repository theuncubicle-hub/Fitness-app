import SwiftData
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What the coach greets her with when she opens the app, picked from what she most needs right now.
struct CoachGreeting: Identifiable, Equatable {
    enum Action: Equatable { case askName, workout, logMeal(Meal), logWater, today }
    let id = UUID()
    var eyebrow: String
    var headline: String
    var detail: String
    var primary: String
    var secondary: String
    var action: Action

    static let enabledKey = "coachGreeting"
    private static let lastShownKey = "coachGreetingLastShown"

    /// Shown when the app opens, at most once every 45 minutes.
    static var isDue: Bool {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: enabledKey) != nil && !defaults.bool(forKey: enabledKey) { return false }
        let last = defaults.double(forKey: lastShownKey)
        return Date().timeIntervalSince1970 - last > 45 * 60
    }

    static func markShown() { UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastShownKey) }

    @MainActor
    static func make(profile: UserProfile, context: ModelContext) async -> CoachGreeting {
        let persona = CoachSettings.shared.persona
        let name = CoachSettings.shared.callMe.isEmpty ? profile.name : CoachSettings.shared.callMe
        let hour = Calendar.current.component(.hour, from: Date())
        let hello = hour < 12 ? "Good morning" : hour < 17 ? "Good afternoon" : "Good evening"
        let helloName = name.isEmpty ? hello : "\(hello), \(name)"

        if name.isEmpty {
            return CoachGreeting(eyebrow: "Nice to meet you", headline: "What should I call you?",
                                 detail: "I'm \(persona.name), your coach. Tell me your name or a nickname and I'll use it when we talk.",
                                 primary: "Save", secondary: "Skip", action: .askName)
        }

        let today = Date().startOfDay
        let tomorrow = today.adding(days: 1)
        let food = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= today && $0.day < tomorrow }))) ?? []
        let doneToday = ((try? context.fetch(FetchDescriptor<Workout>(predicate: #Predicate { $0.startedAt >= today && $0.endedAt != nil }))) ?? []).isEmpty == false
        let plan = Coach.plan(in: context)
        let meal = Meal.now

        // 1) A meal she usually logs by now isn't logged yet.
        if meal != .snacks, !food.contains(where: { $0.meal == meal }) {
            let yesterday = today.adding(days: -1)
            let prior = ((try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= yesterday && $0.day < today }))) ?? [])
                .filter { $0.meal == meal }.map(\.name).filter { !$0.isEmpty }
            let fallback = prior.isEmpty
                ? "Logging as you go keeps your numbers honest. One quick entry and you're set."
                : "Yesterday you had \(prior.prefix(2).joined(separator: " and ").lowercased()). Same again? It only takes a tap."
            let detail = await write(persona: persona, name: name,
                                     facts: "It's \(meal.label.lowercased()) time and they haven't logged \(meal.label.lowercased()) yet. \(prior.isEmpty ? "" : "Yesterday's \(meal.label.lowercased()): \(prior.prefix(3).joined(separator: ", ")).")",
                                     goal: "nudge them to log \(meal.label.lowercased())", fallback: fallback)
            return CoachGreeting(eyebrow: helloName, headline: "Let's log \(meal.label.lowercased()).", detail: detail,
                                 primary: "Log \(meal.label.lowercased())", secondary: "Not now", action: .logMeal(meal))
        }

        // 2) Afternoon and well behind on water.
        let water = ((try? context.fetch(FetchDescriptor<WaterEntry>(predicate: #Predicate { $0.date >= today }))) ?? []).reduce(0) { $0 + $1.oz }
        let weightKg = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])).first?.kg) ?? profile.startWeightKg
        let goal = WaterGoal.oz(weightKg: weightKg)
        if hour >= 12, water < goal * Double(hour - 8) / 12 * 0.6 {
            let cups = Int((goal / 8).rounded())
            let had = Int(water / 8)
            let detail = await write(persona: persona, name: name, facts: "They've had \(had) of \(cups) cups of water today and it's \(hour > 17 ? "evening" : "afternoon").",
                                     goal: "get them to drink a glass of water now", fallback: "Grab a glass now and I'll log it for you.")
            return CoachGreeting(eyebrow: "Quick check-in", headline: "You're at \(had) of \(cups) cups of water.", detail: detail,
                                 primary: "+ Log 1 cup", secondary: "Not now", action: .logWater)
        }

        // 3) A planned workout is up and she hasn't trained today.
        if !doneToday, let day = plan?.nextDay {
            let fallback = "About \(day.items.count * 4 + 8) minutes. Let's get it done."
            let detail = await write(persona: persona, name: name,
                                     facts: "Their next workout is \(day.name) (\(day.focus)) with \(day.items.count) exercises. They haven't worked out yet today.",
                                     goal: "get them to start today's workout", fallback: fallback)
            return CoachGreeting(eyebrow: name.isEmpty ? "Welcome back" : "Welcome back, \(name)", headline: "\(day.name) is up: \(day.focus).",
                                 detail: detail, primary: "See today's workout", secondary: "Later today", action: .workout)
        }

        let detail = await write(persona: persona, name: name, facts: doneToday ? "They already worked out today." : "Nothing is overdue right now.",
                                 goal: "welcome them back with a short, specific encouragement",
                                 fallback: doneToday ? "Workout done today. Nice. Keep logging your food and you're set." : "Everything's on track. Let's keep it that way.")
        return CoachGreeting(eyebrow: helloName, headline: doneToday ? "Great work today." : "Welcome back.", detail: detail,
                             primary: "Let's go", secondary: "Close", action: .today)
    }

    /// One or two sentences in the coach's voice from her real data. Falls back to the built-in line.
    @MainActor
    private static func write(persona: CoachPersona, name: String, facts: String, goal: String, fallback: String) async -> String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            let session = LanguageModelSession(instructions: """
            \(persona.voiceStyle)
            Write one or two short sentences (under 30 words) for a pop-up when the user opens the app. Goal: \(goal).
            Use only the facts given; don't invent numbers. Don't greet, don't introduce yourself, no emojis, no hashtags. \(name.isEmpty ? "Don't use a name." : "You may use their name, \(name), at most once.")
            """)
            let task = Task { try? await session.respond(to: facts).content }
            let timeout = Task { try? await Task.sleep(for: .seconds(3)); task.cancel() }
            let text = await task.value
            timeout.cancel()
            if let t = text?.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\""))), t.count > 10, t.count < 220 {
                return t
            }
        }
        #endif
        return fallback
    }
}

/// The pop-up: the coach waist-up over a card, on a dimmed screen.
struct CoachGreetingOverlay: View {
    let greeting: CoachGreeting
    @Bindable var profile: UserProfile
    var act: (CoachGreeting.Action) -> Void
    var close: () -> Void
    @State private var name = ""
    @State private var shown = false
    @FocusState private var nameFocused: Bool

    var body: some View {
        let persona = CoachSettings.shared.persona
        ZStack {
            Rectangle().fill(.black.opacity(0.45)).background(.ultraThinMaterial).ignoresSafeArea()
                .onTapGesture { close() }
            VStack(spacing: 0) {
                Image(persona.waistUp).resizable().scaledToFit()
                    .frame(height: 260)
                    .zIndex(1)
                    .offset(y: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 8) {
                    Text(greeting.eyebrow.uppercased()).font(.caption.weight(.bold)).foregroundStyle(Color.brand).tracking(0.5)
                    Text(greeting.headline).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    Text(greeting.detail).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if greeting.action == .askName {
                        TextField("Your name or nickname", text: $name)
                            .textContentType(.givenName)
                            .focused($nameFocused)
                            .submitLabel(.done)
                            .onSubmit { saveName() }
                            .padding(12)
                            .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        Text("\(persona.name) will call you this. Change it anytime in Coach style.").font(.caption).foregroundStyle(.secondary)
                    }
                    Button(greeting.primary) {
                        if greeting.action == .askName { saveName() } else { act(greeting.action) }
                    }
                    .buttonStyle(.primary)
                    .disabled(greeting.action == .askName && name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .padding(.top, 8)
                    Button(greeting.secondary) { close() }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .padding(.horizontal, 22).padding(.top, 38).padding(.bottom, 14)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                .shadow(color: .black.opacity(0.2), radius: 24, y: 10)
                .overlay(alignment: .topTrailing) {
                    Button { close() } label: {
                        Image(systemName: "xmark").font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                            .frame(width: 36, height: 36).background(Color.cardRaised, in: Circle())
                    }
                    .padding(12)
                    .accessibilityLabel("Close")
                }
            }
            .padding(.horizontal, 20)
            .scaleEffect(shown ? 1 : 0.94)
            .opacity(shown ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(duration: 0.4)) { shown = true } }
    }

    private func saveName() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        profile.name = n
        Haptics.success()
        close()
    }
}
