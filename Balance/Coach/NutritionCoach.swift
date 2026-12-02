import Foundation
import SwiftData

enum NutritionCoach {
    /// Grams of protein per kg the coach aims for, by goal and life stage.
    static func proteinPerKg(_ a: Assessment, age: Int) -> Double {
        var g: Double
        switch a.goal {
        case .recomposition: g = 2.0
        case .loseWeight, .buildMuscle, .strength: g = 1.8
        case .endurance, .maintain: g = 1.4
        case .generalHealth, .eatingHabits: g = 1.3
        }
        if a.has(.buildMuscle) || a.has(.strength) || a.has(.loseWeight) { g = max(g, 1.8) }
        if age >= 60 || a.lifeStage.isMenopausal || a.boneHealth { g = max(g, 1.4) }
        return g
    }

    /// Body weight used for protein, so targets don't balloon at higher weights.
    static func referenceWeight(weightKg: Double, heightCm: Double) -> Double {
        let h = heightCm / 100
        return min(weightKg, 27 * h * h)
    }

    static func explainTargets(_ t: DailyTargets, profile: UserProfile) -> [String] {
        var out = ["Your body burns about \(t.maintenance) calories a day. \(t.calories < t.maintenance ? "Eating about \(t.maintenance - t.calories) less than that each day leads to steady fat loss." : t.calories > t.maintenance ? "Eating a little more than that supports muscle gain." : "Eating about that much keeps your weight steady.")"]
        if let a = profile.assessment, profile.useCoachMacros {
            out.append("Protein: \(t.proteinG) g. Protein builds and repairs muscle and keeps you full. Your goal (\(a.goal.label.lowercased())) calls for about \(proteinPerKg(a, age: profile.age).clean) g per kg of body weight.")
        } else {
            out.append("Protein: \(t.proteinG) g. It builds and repairs muscle and keeps you full.")
        }
        out.append("Carbs: \(t.carbsG) g. Your main fuel for workouts. Choose mostly whole grains, fruit, vegetables and beans.")
        out.append("Fat: \(t.fatG) g. Needed for hormones and absorbing vitamins. Favor olive oil, nuts, seeds, avocado and fish.")
        out.append("Fiber: aim for \(t.fiberG) g or more. It helps fullness and steadier blood sugar.")
        return out
    }

    // MARK: Meal suggestions

    struct Suggestion: Identifiable, Hashable {
        var id: String { meal.id }
        let meal: MealIdea
        let reason: String
    }

    static func mealType(_ meal: Meal) -> String {
        switch meal {
        case .breakfast: return "breakfast"
        case .lunch: return "lunch"
        case .dinner: return "dinner"
        case .snacks: return "snack"
        }
    }

    static func suggestions(remainingKcal: Double, proteinLeft: Double, meal: Meal, mealsLeft: Int,
                            assessment: Assessment?, count: Int = 3) -> (headline: String, items: [Suggestion]) {
        let type = mealType(meal)
        let pool = CoachLibrary.shared.meals.filter { $0.fits(assessment) }
        let remaining = max(0, remainingKcal)
        let target: Double = meal == .snacks ? min(remaining, 250) : remaining / Double(max(1, mealsLeft))
        var candidates = pool.filter { $0.types.contains(type) && $0.kcal <= remaining + 75 }
        if candidates.isEmpty { candidates = pool.filter { $0.types.contains("snack") && $0.kcal <= max(200, remaining + 50) } }
        let a = assessment
        func score(_ m: MealIdea) -> Double {
            var s = abs(m.kcal - target) / 100
            let density = m.protein / max(1, m.kcal) * 100
            if proteinLeft > 20 { s -= density * 0.6 }
            if a?.cooking == .quick && m.minutes > 15 { s += 1.5 }
            if a?.budget == .tight && !m.budget { s += 1 }
            if let metabolic = a?.metabolic, metabolic != .none { s -= m.fiber / 8 }
            return s
        }
        let picked = candidates.sorted { score($0) < score($1) }.prefix(count)
        let items = picked.map { m -> Suggestion in
            var bits: [String] = ["\(Int(m.kcal)) cal", "\(Int(m.protein)) g protein"]
            if m.minutes <= 10 { bits.append("\(m.minutes) min") }
            if m.fiber >= 8 { bits.append("high fiber") }
            return Suggestion(meal: m, reason: bits.joined(separator: " · "))
        }
        var headline: String
        if remaining < 150 {
            headline = "You're close to your calorie budget. If you're hungry, these are light options."
        } else if proteinLeft > 20 {
            headline = "You have about \(Int(remaining)) calories left and need \(Int(proteinLeft)) g more protein. These help with both."
        } else {
            headline = "You have about \(Int(remaining)) calories left. These fit."
        }
        return (headline, Array(items))
    }

    // MARK: Meal plan and grocery list

    struct MealPlan: Codable, Hashable {
        var createdAt = Date()
        var days: [[String]]
        var checked: Set<String> = []
        /// Meal type for each slot of a day (breakfast, lunch, dinner, snack).
        var slots: [String]?
        /// "day:slot" pairs she locked so Rebuild keeps them.
        var locked: Set<String>?
        static let storeKey = "mealPlan"

        var slotTypes: [String] {
            if let slots { return slots }
            let n = days.first?.count ?? 3
            return Array(["breakfast", "lunch", "dinner", "snack"].prefix(n))
        }
    }

    static func makeMealPlan(days: Int, calories: Int, assessment: Assessment?, keeping old: MealPlan? = nil) -> MealPlan {
        let pool = CoachLibrary.shared.meals.filter { $0.fits(assessment) }
        let tight = assessment?.budget == .tight || GroceryPrices.weeklyBudget > 0
        let snacks = (assessment?.mealsPerDay ?? 3) >= 4
        var uses: [String: Int] = [:]
        var plan: [[String]] = []
        let shares: [(String, Double)] = [("breakfast", 0.25), ("lunch", 0.33), ("dinner", 0.32)] + (snacks ? [("snack", 0.10)] : [])
        let scale = snacks ? 1.0 : 1.0 / 0.9
        for _ in 0..<days {
            var today: [String] = []
            for (type, share) in shares {
                let target = Double(calories) * share * scale
                let d = plan.count, slot = today.count
                if let old, old.locked?.contains("\(d):\(slot)") == true, d < old.days.count, slot < old.days[d].count {
                    today.append(old.days[d][slot]); uses[old.days[d][slot], default: 0] += 1
                    continue
                }
                let options = pool.filter { $0.types.contains(type) && !today.contains($0.id) }
                let best = options.sorted { lhs, rhs in
                    let l = abs(lhs.kcal - target) / 100 + Double(uses[lhs.id, default: 0]) * 2 + (tight ? GroceryPrices.cost(lhs) / 2 : 0)
                    let r = abs(rhs.kcal - target) / 100 + Double(uses[rhs.id, default: 0]) * 2 + (tight ? GroceryPrices.cost(rhs) / 2 : 0)
                    if l == r { return lhs.id < rhs.id }
                    return l < r
                }.first
                if let best {
                    today.append(best.id)
                    uses[best.id, default: 0] += 1
                }
            }
            plan.append(today)
        }
        return MealPlan(days: plan, slots: shares.map(\.0), locked: old?.locked)
    }

    struct GroceryItem: Identifiable, Hashable {
        var id: String { name + "|" + unit }
        let name: String
        let quantity: Double
        let unit: String
        let aisle: String
    }

    struct GrocerySection: Identifiable {
        var id: String { aisle }
        let aisle: String
        let items: [GroceryItem]
    }

    static func groceryList(_ plan: MealPlan) -> [GrocerySection] {
        var totals: [String: GroceryItem] = [:]
        for id in plan.days.flatMap({ $0 }) {
            guard let meal = CoachLibrary.shared.meals.first(where: { $0.id == id }) else { continue }
            for ing in meal.ing {
                let key = ing.n + "|" + ing.u
                let prior = totals[key]?.quantity ?? 0
                totals[key] = GroceryItem(name: ing.n, quantity: prior + ing.q, unit: ing.u, aisle: ing.a)
            }
        }
        let order = ["produce", "protein", "dairy", "bakery", "pantry", "frozen"]
        return order.compactMap { aisle in
            let items = totals.values.filter { $0.aisle == aisle }.sorted { $0.name < $1.name }
            return items.isEmpty ? nil : GrocerySection(aisle: aisle, items: items)
        }
    }

    static func aisleName(_ a: String) -> String {
        switch a {
        case "protein": return "Meat, fish and tofu"
        case "dairy": return "Dairy and eggs"
        default: return a.capitalized
        }
    }

    static func quantityText(_ item: GroceryItem) -> String {
        let q = item.quantity
        let text = q == q.rounded() ? String(Int(q)) : q.formatted(.number.precision(.fractionLength(0...2)))
        return "\(text) \(item.unit)"
    }

    /// Simple, high-protein foods from the meal list to close a protein gap.
    static func proteinBoosters(assessment: Assessment?) -> [String] {
        let all: [(String, String, [String])] = [
            ("Greek yogurt (1 cup)", "vegetarian", ["dairy"]), ("Cottage cheese (1 cup)", "vegetarian", ["dairy"]),
            ("Chicken breast (4 oz)", "omni", []), ("Canned tuna (1 can)", "pescatarian", ["fish"]),
            ("Eggs or egg whites", "vegetarian", ["eggs"]), ("Protein shake", "vegetarian", ["dairy"]),
            ("Edamame (1 cup)", "vegan", ["soy"]), ("Tofu (6 oz)", "vegan", ["soy"]), ("Lentils (1 cup cooked)", "vegan", []),
            ("Turkey jerky (1 oz)", "omni", []), ("Shrimp (4 oz)", "pescatarian", ["shellfish"]),
        ]
        return all.filter { food in
            guard let a = assessment else { return true }
            return a.diet.allows(food.1) && !food.2.contains(where: { a.allergies.map(\.rawValue).contains($0) })
        }.map(\.0)
    }
}

// MARK: - Health and life-stage guidance (wellness information, not medical advice)

struct GuidanceCard: Identifiable, Hashable {
    var id: String { title }
    let title: String
    let symbol: String
    let points: [String]
    let note: String?
}

enum HealthGuidance {
    static func cards(for a: Assessment?, age: Int) -> [GuidanceCard] {
        guard let a else { return [] }
        var out: [GuidanceCard] = []
        if a.lifeStage.isMenopausal {
            out.append(GuidanceCard(title: "Strength through \(a.lifeStage.label.lowercased())", symbol: "figure.strengthtraining.functional", points: [
                "Strength training 2–3 times a week helps keep muscle and supports bone density, which can decline faster during this time.",
                "Weight-bearing activity, like brisk walking and step-ups, also supports bone health.",
                "Balance and mobility work helps you stay steady and comfortable.",
                "Protein at every meal helps maintain muscle. Your target already accounts for this.",
                "Sleep and recovery may change. On low-energy days, a lighter session or yoga still counts.",
            ], note: "Everyone's experience is different. Talk with your doctor about symptoms or bone density testing."))
        }
        if a.boneHealth && !a.lifeStage.isMenopausal {
            out.append(GuidanceCard(title: "Bone health", symbol: "figure.walk", points: [
                "Resistance training and weight-bearing exercise (walking, stairs, step-ups) help maintain bone strength.",
                "Include calcium-rich foods (dairy, fortified plant milks, leafy greens, tofu made with calcium) and get vitamin D.",
                "Balance work lowers the risk of falls.",
            ], note: "If you've been diagnosed with osteoporosis, ask your doctor which movements to avoid."))
        }
        switch a.metabolic {
        case .prediabetes, .insulinResistance, .type2:
            out.append(GuidanceCard(title: a.metabolic == .type2 ? "Exercise and type 2 diabetes" : "Blood sugar friendly habits", symbol: "drop", points: [
                "Both strength training and cardio help your muscles use blood sugar better.",
                "A 10–15 minute walk after meals can help blunt blood sugar spikes.",
                "Build meals around protein, vegetables and high-fiber carbs. Meal ideas highlight high-fiber options.",
                "Spreading carbs evenly through the day tends to be easier on blood sugar than one big carb-heavy meal.",
            ] + (a.metabolic == .type2 ? ["If you take insulin or medicines that can cause lows, check your glucose before and after exercise and carry a fast-acting carb."] : []),
            note: "Balance offers general wellness guidance only. Follow your care team's advice about medication, glucose targets and exercise."))
        case .type1:
            out.append(GuidanceCard(title: "Exercising with type 1 diabetes", symbol: "drop", points: [
                "Check your glucose before, during (for longer sessions) and after exercise.",
                "Keep fast-acting carbs with you during every workout.",
                "Strength training and cardio can affect glucose differently. Note how you respond.",
                "Lows can happen hours after exercise, including overnight.",
            ], note: "Balance doesn't give insulin or carb dosing advice. Work out exercise adjustments with your diabetes care team."))
        case .none: break
        }
        if age >= 60 {
            out.append(GuidanceCard(title: "Strong and steady", symbol: "figure.walk.motion", points: [
                "Strength training is one of the best things you can do to stay independent: getting up from a chair, carrying groceries, climbing stairs.",
                "Practice balance daily: stand on one foot near a counter for 20–30 seconds each side.",
                "Warm up a little longer and progress gradually; your plan already does this.",
            ], note: nil))
        }
        if a.pregnantOrPostpartum {
            out.append(GuidanceCard(title: "Pregnancy and postpartum", symbol: "heart", points: [
                "Your plan is kept gentle, with no high-impact moves or heavy lifts from the floor.",
                "Stop and call your provider if you feel dizzy, short of breath before exercising, chest pain, or have bleeding or fluid leakage.",
                "After birth, ease back in and consider pelvic floor guidance from a specialist.",
            ], note: "Please get your doctor or midwife's OK before starting or changing exercise."))
        }
        if !a.limitations.isEmpty || !a.doctorRestrictions.isEmpty || !a.injuriesNote.isEmpty {
            let areas = a.limitations.map(\.label).sorted().joined(separator: ", ")
            out.append(GuidanceCard(title: "Protecting your joints", symbol: "bandage", points: [
                areas.isEmpty ? "Your plan avoids the movements you flagged." : "Your plan avoids exercises that load your \(areas.lowercased()) the most.",
                "Mild muscle effort is normal; sharp or joint pain isn't. Stop that exercise and ask the coach for a swap.",
                "Use the easier version listed on each exercise when needed.",
            ], note: a.doctorRestrictions.isEmpty ? "If pain persists, see a doctor or physical therapist." : "Follow your doctor's instructions: \(a.doctorRestrictions)"))
        }
        return out
    }
}
