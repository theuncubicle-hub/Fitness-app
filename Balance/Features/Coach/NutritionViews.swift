import SwiftData
import SwiftUI

/// A recipe: servings, cost, times, ingredients, steps, one-tap logging and Add to plan.
struct MealIdeaView: View {
    let meal: MealIdea
    var plan: NutritionCoach.MealPlan? = nil
    var savePlan: ((NutritionCoach.MealPlan) -> Void)? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mealSlot: Meal = .now
    @State private var logged = false
    @State private var servings = 1
    @State private var addToPlan = false

    var body: some View {
        let k = Double(servings)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(meal.name).font(.title2.weight(.bold))
                HStack(spacing: 20) {
                    if NoNumbers.isOn {
                        StatValue(value: "\(meal.minutes) min", caption: "Time")
                    } else {
                        StatValue(value: "\(Int(meal.kcal))", caption: "Calories")
                        StatValue(value: "\(Int(meal.protein))g", caption: "Protein")
                        StatValue(value: "\(meal.minutes) min", caption: "Time")
                    }
                    if GroceryPrices.isOn { StatValue(value: GroceryPrices.money(GroceryPrices.cost(meal)), caption: "Per serving") }
                }
                .card()
                Text(timing).font(.subheadline).foregroundStyle(.secondary)
                Stepper("Servings: \(servings)", value: $servings, in: 1...12).card(padding: 12)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ingredients").font(.headline)
                    ForEach(meal.ing, id: \.self) { i in
                        let q = i.q * k
                        HStack {
                            Text(i.n).font(.subheadline)
                            Spacer()
                            Text("\(q == q.rounded() ? String(Int(q)) : q.formatted(.number.precision(.fractionLength(0...2)))) \(i.u)").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Steps").font(.headline)
                    ForEach(Array(meal.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
                            Text(s).font(.subheadline)
                        }
                    }
                }
                .card()
                Text("Nutrition and prices are estimates. Brands, portions and stores vary.").font(.caption).foregroundStyle(.secondary)
                Picker("Meal", selection: $mealSlot) {
                    ForEach(Meal.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Button(logged ? "Logged" : "Log 1 serving to \(mealSlot.label)") {
                    Self.log(meal, servings: 1, meal: mealSlot, in: context)
                    logged = true
                }
                .buttonStyle(.primary)
                .disabled(logged)
                if let plan, savePlan != nil {
                    Button("Add to my plan") { addToPlan = true }.buttonStyle(.soft).frame(maxWidth: .infinity)
                        .confirmationDialog("Add to which day?", isPresented: $addToPlan) {
                            ForEach(plan.days.indices, id: \.self) { d in
                                Button(dayName(d, plan)) { add(to: d, plan) }
                            }
                        }
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
    }

    private var timing: String {
        var bits = ["\(meal.handsOn) min hands-on"]
        if meal.cooking > 0 {
            let where_ = meal.heat == "oven" ? "in the oven" : meal.heat == "slow" ? "in the slow cooker" : meal.heat == "fridge" ? "chilling" : "cooking"
            bits.append(meal.cooking >= 60 ? "\(meal.cooking / 60) hr \(where_)" : "\(meal.cooking) min \(where_)")
        }
        if meal.makeAhead == true { bits.append("make ahead") }
        if meal.freezes == true { bits.append("freezes well") }
        return bits.joined(separator: " · ")
    }

    private func dayName(_ d: Int, _ plan: NutritionCoach.MealPlan) -> String {
        (Calendar.current.date(byAdding: .day, value: d, to: plan.createdAt.startOfDay) ?? Date()).formatted(.dateTime.weekday(.wide))
    }

    private func add(to d: Int, _ plan: NutritionCoach.MealPlan) {
        var p = plan
        let types = p.slotTypes
        let slot = types.firstIndex { meal.types.contains($0) } ?? min(2, types.count - 1)
        guard d < p.days.count, slot < p.days[d].count else { return }
        p.days[d][slot] = meal.id
        savePlan?(p)
        Haptics.success()
        dismiss()
    }

    static func log(_ meal: MealIdea, servings: Double, meal slot: Meal, in context: ModelContext) {
        let draft = FoodDraft(key: "meal-\(meal.id)", name: meal.name, source: .custom, baseLabel: "1 serving", baseGrams: nil,
                              kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat, fiber: meal.fiber)
        FoodLog.log(draft, multiplier: servings, amountLabel: servings == 1 ? "1 serving" : "\(servings.clean) servings", meal: slot, day: Date(), in: context)
        Haptics.success()
    }
}

/// Plain-English explanation of her calorie and macro targets.
struct NutritionExplainView: View {
    @Bindable var profile: UserProfile
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]

    var body: some View {
        let t = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(NutritionCoach.explainTargets(t, profile: profile), id: \.self) { line in
                    Text(line).font(.subheadline).card()
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Easy ways to add protein").font(.headline)
                    ForEach(NutritionCoach.proteinBoosters(assessment: profile.assessment), id: \.self) { f in
                        Label(f, systemImage: "plus.circle").font(.subheadline)
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 6) {
                    Text("Around workouts").font(.headline)
                    Text("Before: a light snack with carbs and a little protein 1–2 hours ahead, like a banana with yogurt.").font(.subheadline)
                    Text("After: a meal with 20–40 g of protein and some carbs within a few hours helps recovery.").font(.subheadline)
                }
                .card()
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Your targets")
    }
}
