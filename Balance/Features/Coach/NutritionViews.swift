import SwiftData
import SwiftUI

/// A meal idea: macros, ingredients, steps, and one-tap logging.
struct MealIdeaView: View {
    let meal: MealIdea
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mealSlot: Meal = .now
    @State private var logged = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(meal.name).font(.title2.weight(.bold))
                HStack(spacing: 20) {
                    StatValue(value: "\(Int(meal.kcal))", caption: "Calories")
                    StatValue(value: "\(Int(meal.protein))g", caption: "Protein")
                    StatValue(value: "\(Int(meal.carbs))g", caption: "Carbs")
                    StatValue(value: "\(Int(meal.fat))g", caption: "Fat")
                }
                .card()
                Label("\(meal.minutes) minutes · \(Int(meal.fiber)) g fiber", systemImage: "clock").font(.subheadline).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ingredients").font(.headline)
                    ForEach(meal.ing, id: \.self) { i in
                        HStack {
                            Text(i.n).font(.subheadline)
                            Spacer()
                            Text("\(i.q == i.q.rounded() ? String(Int(i.q)) : i.q.clean) \(i.u)").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Steps").font(.headline)
                    ForEach(Array(meal.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(i + 1).").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                            Text(s).font(.subheadline)
                        }
                    }
                }
                .card()
                Text("Nutrition is an estimate. Brands and portions vary.").font(.caption).foregroundStyle(.secondary)
                Picker("Meal", selection: $mealSlot) {
                    ForEach(Meal.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Button(logged ? "Logged" : "Log to \(mealSlot.label)") {
                    let draft = FoodDraft(key: "meal-\(meal.id)", name: meal.name, source: .custom, baseLabel: "1 serving", baseGrams: nil,
                                          kcal: meal.kcal, protein: meal.protein, carbs: meal.carbs, fat: meal.fat, fiber: meal.fiber)
                    FoodLog.log(draft, multiplier: 1, amountLabel: "1 serving", meal: mealSlot, day: Date(), in: context)
                    Haptics.success()
                    logged = true
                }
                .buttonStyle(.primary)
                .disabled(logged)
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
    }
}

/// A few days of meals that fit her budget, with a grocery list.
struct MealPlanView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<StoredDoc> { $0.key == "mealPlan" }) private var docs: [StoredDoc]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var days = 5
    @State private var tab = 0
    @State private var meal: MealIdea?

    private var plan: NutritionCoach.MealPlan? {
        docs.first.flatMap { try? JSONDecoder().decode(NutritionCoach.MealPlan.self, from: $0.data) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let plan {
                    Picker("View", selection: $tab) {
                        Text("Meals").tag(0)
                        Text("Grocery list").tag(1)
                    }
                    .pickerStyle(.segmented)
                    if tab == 0 { mealsList(plan) } else { groceries(plan) }
                    Button("Make a new plan") { build() }.buttonStyle(.soft).frame(maxWidth: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Plan your meals").font(.title3.weight(.bold))
                        Text("Balance picks simple meals that fit your calories, protein and food preferences, then builds a grocery list.")
                            .font(.subheadline).foregroundStyle(.secondary)
                        PickerCard(title: "How many days?", options: [3, 5, 7], label: { "\($0) days" }, selection: $days)
                        Button("Build my meal plan") { build() }.buttonStyle(.primary)
                    }
                    .card()
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Meal plan")
        .sheet(item: $meal) { m in NavigationStack { MealIdeaView(meal: m) } }
    }

    private func build() {
        let t = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        let p = NutritionCoach.makeMealPlan(days: plan?.days.count ?? days, calories: t.calories, assessment: profile.assessment)
        DocStore.save(p, key: NutritionCoach.MealPlan.storeKey, in: context)
        try? context.save()
        Haptics.success()
    }

    private func mealsList(_ plan: NutritionCoach.MealPlan) -> some View {
        ForEach(Array(plan.days.enumerated()), id: \.offset) { i, ids in
            let meals = ids.compactMap { id in CoachLibrary.shared.meals.first { $0.id == id } }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Day \(i + 1)").font(.headline)
                    Spacer()
                    Text("\(Int(meals.reduce(0) { $0 + $1.kcal })) cal · \(Int(meals.reduce(0) { $0 + $1.protein })) g protein")
                        .font(.caption).foregroundStyle(.secondary)
                }
                ForEach(meals) { m in
                    Button { meal = m } label: {
                        HStack {
                            Text(m.name).font(.subheadline).foregroundStyle(.primary)
                            Spacer()
                            Text("\(Int(m.kcal))").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func groceries(_ plan: NutritionCoach.MealPlan) -> some View {
        ForEach(NutritionCoach.groceryList(plan)) { section in
            VStack(alignment: .leading, spacing: 8) {
                Text(NutritionCoach.aisleName(section.aisle)).font(.headline)
                ForEach(section.items) { item in
                    let done = plan.checked.contains(item.id)
                    Button { toggle(item.id, plan: plan) } label: {
                        HStack {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(done ? Color.positive : Color.secondary)
                            Text(item.name).font(.subheadline).strikethrough(done).foregroundStyle(done ? Color.secondary : Color.primary)
                            Spacer()
                            Text(NutritionCoach.quantityText(item)).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .card()
        }
    }

    private func toggle(_ id: String, plan: NutritionCoach.MealPlan) {
        var p = plan
        p.checked.toggle(id)
        DocStore.save(p, key: NutritionCoach.MealPlan.storeKey, in: context)
        try? context.save()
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
