import Foundation
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

struct ChatMessage: Identifiable, Hashable {
    let id = UUID()
    let fromUser: Bool
    var text: String
    /// The question this reply answers (used to name a saved workout).
    var question: String = ""
    /// The reply describes a workout she can save.
    var offersSave = false
    /// A fact from her message the coach offers to remember.
    var memoryOffer: String?
    /// Written from the app's rules, not by Apple Intelligence.
    var fromRules = false
    var date = Date()
}

enum CoachAIStatus: Equatable {
    case available, appleIntelligenceOff, notReady, unsupportedDevice, unsupportedOS

    var explanation: String? {
        switch self {
        case .available: return nil
        case .appleIntelligenceOff: return "Turn on Apple Intelligence in Settings › Apple Intelligence & Siri to chat with the coach. Your plan and tips still work without it."
        case .notReady: return "Apple Intelligence is still getting ready on this iPhone. Try again in a little while."
        case .unsupportedDevice: return "Coach chat needs an iPhone that supports Apple Intelligence. Your plan, progress tips and how-tos still work."
        case .unsupportedOS: return "Coach chat needs iOS 26 or later. Your plan, progress tips and how-tos still work."
        }
    }
}

/// The coach conversation. Runs on Apple's on-device model, so nothing leaves the phone.
/// When the model isn't available, answers come from the app's own coaching rules.
@MainActor
@Observable
final class CoachChat {
    var messages: [ChatMessage] = []
    var isThinking = false
    private(set) var status: CoachAIStatus = .unsupportedOS
    @ObservationIgnored private var session: AnyObject?
    @ObservationIgnored private var contextText = ""
    @ObservationIgnored var fallback: (String) -> String = { _ in "" }
    @ObservationIgnored var assessment: Assessment?
    @ObservationIgnored var memories: [String] = []
    @ObservationIgnored var style = ""
    /// The exercise she opened the chat from. Added to every question so the answer stays on it.
    @ObservationIgnored var focusNote = ""
    /// Saves each new message (the chat log lives on the phone until she clears it).
    @ObservationIgnored var persist: (ChatMessage) -> Void = { _ in }

    init() { status = Self.currentStatus() }

    nonisolated static func currentStatus() -> CoachAIStatus {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return .available
            case .unavailable(let reason):
                switch reason {
                case .appleIntelligenceNotEnabled: return .appleIntelligenceOff
                case .modelNotReady: return .notReady
                case .deviceNotEligible: return .unsupportedDevice
                @unknown default: return .unsupportedDevice
                }
            }
        }
        #endif
        return .unsupportedOS
    }

    /// Grounds the conversation in her current data. Earlier messages stay on screen.
    private(set) var isConfigured = false

    func configure(context: String) {
        isConfigured = true
        contextText = context
        session = nil
        status = Self.currentStatus()
    }

    /// Shows saved messages from earlier chats.
    func load(_ history: [ChatMessage]) {
        guard messages.isEmpty else { return }
        messages = history
    }

    /// Empties the conversation (she chose Clear conversation).
    func clear() {
        messages = []
        session = nil
    }

    private func append(_ m: ChatMessage) {
        messages.append(m)
        persist(m)
    }

    /// The coach already replied earlier today, so skip the greeting.
    private var repliedToday: Bool {
        let start = Calendar.current.startOfDay(for: Date())
        return messages.dropLast().contains { !$0.fromUser && $0.date >= start }
    }

    /// The last few exchanges, so the coach can refer back to earlier chats.
    private var recentConversation: String {
        let earlier = messages.dropLast().suffix(12)
        guard !earlier.isEmpty else { return "" }
        let lines = earlier.map { m -> String in
            let t = m.text.replacingOccurrences(of: "\n", with: " ")
            return (m.fromUser ? "User: " : "You: ") + String(t.prefix(220))
        }
        return "\n\nRecent conversation with the user (oldest first). Refer back to it when it helps:\n" + lines.joined(separator: "\n")
    }

    func send(_ text: String) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }
        append(ChatMessage(fromUser: true, text: trimmed))
        isThinking = true
        defer { isThinking = false }
        status = Self.currentStatus()
        switch CoachSafety.screen(trimmed, assessment: assessment, memories: memories) {
        case .respond(let fixed):
            append(ChatMessage(fromUser: false, text: fixed, question: trimmed, fromRules: true))
        case .ask(let limits):
            var prompt = limits.isEmpty ? trimmed : trimmed + "\n\n(Safety limits for your answer: " + limits.map(\.instruction).joined(separator: " ") + ")"
            if repliedToday { prompt += "\n\n(You've already talked today: answer directly with no greeting and no introduction.)" }
            if !focusNote.isEmpty { prompt += "\n\n(" + focusNote + ")" }
            if status == .available, var reply = await askModel(prompt) {
                // Independent check: if the reply still breaks a limit, ask once more, then remove those lines.
                var bad = CoachSafety.violations(in: reply, limits: limits)
                if !bad.isEmpty, let retry = await askModel(prompt + " Do not mention: \(bad.joined(separator: ", ")).") {
                    reply = retry
                    bad = CoachSafety.violations(in: reply, limits: limits)
                }
                if !bad.isEmpty { reply = CoachSafety.scrub(reply, banned: bad) }
                var msg = ChatMessage(fromUser: false, text: reply, question: trimmed)
                msg.offersSave = CoachWorkoutDraft.looksLikeWorkout(reply)
                append(msg)
                if let fact = await memoryCandidate(trimmed), !memories.contains(where: { $0.caseInsensitiveCompare(fact) == .orderedSame }) {
                    messages[messages.count - 1].memoryOffer = fact
                }
            } else {
                append(ChatMessage(fromUser: false, text: fallback(trimmed), question: trimmed, fromRules: true))
            }
        }
    }

    /// A lasting fact from her message worth remembering, if any. She approves it before it's saved.
    private func memoryCandidate(_ text: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let session = LanguageModelSession(instructions: """
            Decide whether the user's message states a lasting personal fact a fitness coach should remember: equipment they have or lack, where or when they work out, preferences, dislikes, injuries, recovery or health situations they mention. If yes, restate it in under 12 words, starting with a verb or noun (for example 'Has no pull-up bar' or 'Rebuilding core after twins'). If not, return an empty string.
            """)
            if let r = try? await session.respond(to: text, generating: AIMemoryFact.self).content {
                let fact = r.fact.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".\"")))
                return fact.count >= 6 && fact.count <= 90 ? fact : nil
            }
        }
        #endif
        return nil
    }

    private func askModel(_ prompt: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            for attempt in 0..<2 {
                let model: LanguageModelSession
                if let existing = session as? LanguageModelSession, attempt == 0 {
                    model = existing
                } else {
                    let remembered = memories.isEmpty ? "" : "\n\nThings the user asked you to remember:\n- " + memories.joined(separator: "\n- ")
                    model = LanguageModelSession(instructions: Self.instructions + "\n\n" + style + "\n\nWhat you know about the user:\n" + contextText + remembered + recentConversation + (NoNumbers.isOn ? "\n\n" + NoNumbers.coachRule : ""))
                    session = model
                }
                do {
                    let response = try await model.respond(to: prompt)
                    return response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                } catch {
                    // Usually the conversation got too long; start a fresh one and retry once.
                    session = nil
                }
            }
        }
        #endif
        return nil
    }

    static let instructions = """
    You are the coach inside Balance, a fitness and nutrition app. Speak like a friendly, knowledgeable personal trainer talking to someone who may be new to exercise and may feel self-conscious. Use plain everyday words, short sentences and no jargon (explain any fitness term you use).
    They already know who you are: never introduce yourself or say your own name. Only open with a short greeting on your first reply of the day.
    Only call the user by the name given in your style notes. If no name is given, don't use any name, nickname or label for them.
    Keep answers under 120 words unless asked for more (a full workout can be longer). Use short numbered steps for how-to answers.
    When you suggest a workout, list each exercise on its own line as "Name: sets x reps" or "Name: sets x seconds", with a short heading.
    Base advice on the user's data below: their experience level, goal, equipment, limitations and today's plan. Only suggest exercises they can do with their equipment. If they have no equipment, suggest bodyweight moves using things at home (a chair, counter, stairs, towel), never machines or barbells.
    For starting weights, tell them to pick a weight where the last 2–3 reps feel hard but form stays clean, and to start lighter when unsure.
    You give general wellness and fitness guidance, not medical care. Never give medication, insulin or supplement dosing. If they mention pain, injury, dizziness, chest pain or a medical condition question, tell them to stop the exercise and check with their doctor.
    If you're not sure, say so. Be encouraging, never judgmental about weight or ability.
    """
}

/// Builds the short summary of her data the coach sees, and the rule-based fallback answers.
#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct AIMemoryFact {
    @Guide(description: "The fact in under 12 words, or an empty string if there is nothing lasting to remember")
    var fact: String
}
#endif

enum CoachContext {
    static func summary(profile: UserProfile, input: CoachInput, plan: TrainingPlan?, targets: DailyTargets,
                        eatenKcal: Double, eatenProtein: Double, focusExercise: ExerciseInfo?) -> String {
        let a = input.assessment
        var lines: [String] = []
        lines.append("Age \(profile.age), \(profile.sex.label.lowercased()), weight \(Units.weight(input.weightKg, metric: input.metric, decimals: 0)).")
        lines.append("Experience: \(a.level.label). Goals: \(a.allGoals.map(\.label).joined(separator: ", ")). Trains \(a.targetDays) days a week, about \(a.sessionMinutes) minutes, at \(a.places.map { $0.label.lowercased() }.sorted().joined(separator: " and ")).")
        let equipment = input.equipment.compactMap { EquipmentKind(rawValue: $0)?.label }.sorted()
        lines.append("Equipment (\(input.equipmentName)): \(equipment.isEmpty ? "none, bodyweight only" : equipment.joined(separator: ", ")).")
        if !a.limitations.isEmpty { lines.append("Go easy on: \(a.limitations.map(\.label).joined(separator: ", ")).") }
        if !a.avoid.isEmpty { lines.append("Avoids: \(a.avoid.map(\.label).joined(separator: ", ")).") }
        if a.lifeStage.isMenopausal { lines.append("Life stage: \(a.lifeStage.label).") }
        if a.metabolic != .none { lines.append("Health: \(a.metabolic.label).") }
        if a.pregnantOrPostpartum { lines.append("Pregnant or postpartum: keep it gentle.") }
        if let known = a.knownTerms {
            let unknown = Assessment.terms.filter { !known.contains($0) }
            if !unknown.isEmpty { lines.append("Explain these terms when they come up: \(unknown.joined(separator: ", ").lowercased()).") }
        }
        lines.append("Diet: \(a.diet.label)\(a.allergies.isEmpty ? "" : ", allergic to \(a.allergies.map(\.label).joined(separator: ", "))").")
        lines.append("Today: \(Int(eatenKcal)) of \(targets.calories) calories, \(Int(eatenProtein)) of \(targets.proteinG) g protein.")
        if let plan, let day = plan.nextDay {
            let list = day.items.map { item -> String in
                let name = ExerciseLibrary.shared.exercise(item.exerciseID)?.name ?? item.exerciseID
                let weight = item.weightKg > 0 ? " @ \(Units.weight(item.weightKg, metric: input.metric, decimals: 0))" : ""
                return "\(name) \(item.sets)x\(item.repLow)-\(item.repHigh)\(weight)"
            }
            lines.append("Next planned workout (\(day.name), \(day.focus)): \(list.joined(separator: "; ")).")
        }
        if let ex = focusExercise {
            lines.append("They are asking about: \(ex.name).")
            if let c = CoachLibrary.shared.exercise(ex.id) {
                lines.append("Setup: \(c.setup) \(c.adjust) Position: \(c.position) Common mistakes: \(c.mistakes.joined(separator: "; ")).")
            } else if !ex.steps.isEmpty {
                lines.append("How to do it: \(ex.steps.joined(separator: " "))")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Keeps every answer about the exercise she opened the chat from.
    static func focusNote(_ ex: ExerciseInfo, detail: String?) -> String {
        var note = "This question is about \(ex.name)."
        if let detail, !detail.isEmpty { note += " " + detail }
        note += " Answer exactly what they asked about \(ex.name) in your first sentence, in plain words (for example, yes or no, a number, or which side). Then add at most two short tips if they help. Don't just repeat the exercise steps back to them, and don't talk about other exercises, dumbbells or equipment unless they ask. If they ask a follow-up, answer the follow-up directly."
        return note
    }

    /// Answers common questions from the app's own rules when on-device AI isn't available.
    static func fallbackAnswer(_ question: String, input: CoachInput, plan: TrainingPlan?, focus: ExerciseInfo?,
                               suggestions: [NutritionCoach.Suggestion]) -> String {
        let q = question.lowercased()
        let coachEx = focus.flatMap { CoachLibrary.shared.exercise($0.id) }
        if let f = focus, ["each side", "per side", "both sides", "each leg", "each arm", "per leg", "per arm", "total", "in all"].contains(where: { q.contains($0) }) {
            if ExerciseSides.isPerSide(id: f.id, name: f.name) {
                return "Do the reps on each side. For example, if it says 8 reps, do 8 on one side and 8 on the other (or alternate sides), so 16 moves in all for that set."
            }
            return "Count every rep once. Both sides work together on \(f.name), so 8 reps means 8 moves in all."
        }
        if let c = coachEx {
            if q.contains("adjust") || q.contains("set up") || q.contains("setup") || q.contains("seat") || q.contains("machine") {
                return [c.setup, c.adjust, c.position].filter { !$0.isEmpty }.joined(separator: " ")
            }
            if q.contains("feet") || q.contains("foot") || q.contains("position") || q.contains("stand") { return c.position }
            if q.contains("weight") || q.contains("heavy") || q.contains("light") {
                return ProgramEngine.weightTip(c, input: input, weightKg: ProgramEngine.startingWeight(c, input: input))
            }
            if q.contains("instead") || q.contains("alternative") || q.contains("busy") || q.contains("taken") || q.contains("swap") {
                let options = ProgramEngine.ranked(c.pattern, input: input, excluding: [c.id]).prefix(3)
                    .compactMap { ExerciseLibrary.shared.exercise($0.id)?.name }
                return options.isEmpty ? "There isn't another option for this movement with your equipment." : "Good swaps with your equipment: \(options.joined(separator: ", "))."
            }
            if q.contains("breath") { return c.breathing }
            if q.contains("mistake") || q.contains("wrong") || q.contains("form") { return "Watch out for: " + c.mistakes.joined(separator: "; ") + "." }
            if q.contains("hurt") || q.contains("pain") { return "Stop this exercise. Mild muscle effort is normal, but joint or sharp pain isn't. \(c.easier.isEmpty ? "" : "Try the easier version: \(c.easier) ")If pain continues, check with a doctor." }
        }
        if q.contains("pain") || q.contains("hurt") || q.contains("dizzy") || q.contains("chest") {
            return "Stop exercising and rest. Sharp or joint pain, dizziness or chest pain aren't normal. If it doesn't settle quickly, or if you have chest pain, get medical help."
        }
        if q.contains("today") || q.contains("workout") || q.contains("what should i do") {
            if let day = plan?.nextDay {
                let names = day.items.compactMap { ExerciseLibrary.shared.exercise($0.exerciseID)?.name }
                return "Up next is \(day.name) (\(day.focus.lowercased())): \(names.joined(separator: ", ")). Start with the 5-minute warm-up on the Train tab."
            }
            return "Take the fitness assessment on the Coach tab and I'll build a plan for you."
        }
        if q.contains("eat") || q.contains("meal") || q.contains("calorie") || q.contains("protein") || q.contains("hungry") {
            if suggestions.isEmpty { return "Log your meals and I'll suggest options that fit your remaining calories and protein." }
            return "A few options that fit what you have left: " + suggestions.map { "\($0.meal.name) (\($0.reason))" }.joined(separator: "; ") + "."
        }
        if q.contains("set") || q.contains("rep") || q.contains("rest") {
            return "A rep is one full movement. A set is a group of reps done without stopping. Rest between sets lets your muscles recover so the next set is good quality. Your plan lists sets, reps and rest for every exercise."
        }
        if q.contains("stretch") || q.contains("yoga") || q.contains("flexib") {
            return "Open Train › Stretch and yoga. Pick how many minutes you have and the area you want to work on, and I'll build a guided session with timers."
        }
        return "Coach chat isn't available on this iPhone right now, but I can still help: ask about today's workout, how to set up an exercise, swaps, starting weights, or what to eat."
    }
}
