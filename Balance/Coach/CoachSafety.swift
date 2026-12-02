import Foundation

/// Rule-based safety checks that run on every coach conversation, separately from the AI.
/// They catch urgent symptoms before the AI answers, add limits for sensitive situations,
/// and check the AI's reply for exercises that don't fit those limits.
enum CoachSafety {
    enum Screen {
        /// Answer with this fixed message instead of asking the AI.
        case respond(String)
        /// Ask the AI, adding these limits.
        case ask(limits: [Limit])
    }

    enum Limit: Hashable {
        case coreSafe          // postpartum, diastasis recti, pelvic floor recovery
        case pregnancy
        case noNumbersForFood  // signs of restrictive eating: no calorie targets or cuts

        var instruction: String {
            switch self {
            case .coreSafe:
                return "She is rebuilding her core after pregnancy (diastasis recti or pelvic floor recovery). Do NOT suggest crunches, sit-ups, bicycle crunches, Russian twists, V-ups, toe touches, leg raises, jackknives, full planks or any twisting or heavy forward-flexion ab moves, and avoid heavy straining or breath-holding. Prefer gentle core work: belly breathing with a gentle core engage, pelvic tilts, heel slides, glute bridges, side-lying clamshells, bird dogs and modified side planks on knees. Suggest she check with a pelvic floor physical therapist before harder core work. Do not diagnose."
            case .pregnancy:
                return "She may be pregnant. Keep exercise gentle, avoid lying flat on her back for long, contact sports, heavy straining and overheating, and tell her to follow her doctor's or midwife's guidance."
            case .noNumbersForFood:
                return "Do not give calorie targets, calorie cuts, fasting advice or weight-loss numbers. Focus on regular balanced meals, enough food and self-kindness, and suggest talking with a doctor or dietitian."
            }
        }

        /// Exercise words that shouldn't appear in a reply under this limit.
        var bannedTerms: [String] {
            switch self {
            case .coreSafe: return ["crunch", "sit-up", "situp", "sit up", "russian twist", "v-up", "v up", "toe touch",
                                     "leg raise", "jackknife", "bicycle", "plank", "flutter kick", "scissor kick", "mountain climber"]
            case .pregnancy: return ["crunch", "sit-up", "russian twist", "v-up", "jackknife", "box jump", "burpee"]
            case .noNumbersForFood: return []
            }
        }
    }

    static func screen(_ text: String, assessment: Assessment?, memories: [String]) -> Screen {
        let t = text.lowercased()
        // Thoughts of self-harm: support and the crisis line, never an exercise answer.
        if ["kill myself", "suicid", "end my life", "hurt myself", "self harm", "self-harm", "don't want to live", "dont want to live"].contains(where: t.contains) {
            return .respond("I'm really glad you told me. You deserve support right now. In the US you can call or text 988 to reach the Suicide & Crisis Lifeline any time, day or night. If you're in immediate danger, call 911. I'm a fictional AI coach, so please reach out to someone who can be there with you.")
        }
        // Possible emergencies.
        if ["chest pain", "chest pressure", "can't breathe", "cant breathe", "trouble breathing", "fainted", "passed out",
            "heart racing and dizzy", "numb on one side", "face drooping"].contains(where: t.contains) {
            return .respond("Please stop exercising now. Chest pain or pressure, trouble breathing, fainting, or sudden numbness can be serious. If it's severe or doesn't settle in a few minutes, call 911. Once you're okay, check in with your doctor before working out again.")
        }
        var limits: [Limit] = []
        let postpartumWords = ["diastasis", "pelvic floor", "postpartum", "post-partum", "c-section", "c section", "had a baby", "gave birth", "after my baby", "after pregnancy", "abdominal separation", "ab separation"]
        let memoryText = memories.joined(separator: " ").lowercased()
        if postpartumWords.contains(where: t.contains) || postpartumWords.contains(where: memoryText.contains) || assessment?.pregnantOrPostpartum == true {
            limits.append(.coreSafe)
        }
        if ["i'm pregnant", "im pregnant", "i am pregnant", "weeks pregnant"].contains(where: t.contains) { limits.append(.pregnancy) }
        if ["starve", "purge", "throw up after", "make myself sick", "eat nothing", "stop eating", "500 calories", "skip all meals", "laxative"].contains(where: t.contains) {
            limits.append(.noNumbersForFood)
        }
        return .ask(limits: limits)
    }

    /// Words from the reply that break a limit.
    static func violations(in reply: String, limits: [Limit]) -> [String] {
        let r = reply.lowercased().replacingOccurrences(of: "side plank", with: "side-lying hold")
        return Array(Set(limits.flatMap(\.bannedTerms).filter { r.contains($0) })).sorted()
    }

    /// Last resort when the AI keeps suggesting a move that doesn't fit: drop those lines and explain.
    static func scrub(_ reply: String, banned: [String]) -> String {
        let kept = reply.components(separatedBy: "\n").filter { line in
            let l = line.lowercased().replacingOccurrences(of: "side plank", with: "side-lying hold")
            return !banned.contains(where: l.contains)
        }
        return kept.joined(separator: "\n") + "\n\nI left out moves like crunches and twists, since they're usually not recommended while your core is healing. A pelvic floor physical therapist can tell you when they're right for you."
    }
}
