import SwiftData
import SwiftUI

// MARK: - Prices

/// Typical US grocery prices (estimates). She can set her own price for any item or turn prices off.
enum GroceryPrices {
    static let showKey = "groceryPricesOn"
    static let budgetKey = "weeklyGroceryBudget"
    static let overridesKey = "groceryPriceOverrides"
    static let infoSeenKey = "groceryPricesInfoSeen"

    static var isOn: Bool { UserDefaults.standard.object(forKey: showKey) as? Bool ?? true }
    static var weeklyBudget: Double { UserDefaults.standard.double(forKey: budgetKey) }

    private static let bundled: [String: Double] = {
        guard let url = Bundle.main.url(forResource: "grocery_prices", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let dict = try? JSONDecoder().decode([String: Double].self, from: data) else { return [:] }
        return dict
    }()

    static var overrides: [String: Double] {
        get { UserDefaults.standard.dictionary(forKey: overridesKey) as? [String: Double] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: overridesKey) }
    }

    static func key(_ name: String, _ unit: String) -> String { "\(name)|\(unit)" }

    /// Price for one unit (one cup, one oz, one whole…).
    static func unitPrice(_ name: String, _ unit: String) -> Double {
        let k = key(name, unit)
        return overrides[k] ?? bundled[k] ?? 0
    }

    static func cost(_ meal: MealIdea) -> Double {
        meal.ing.reduce(0) { $0 + unitPrice($1.n, $1.u) * $1.q }
    }

    static func money(_ v: Double) -> String { v.formatted(.currency(code: "USD").precision(.fractionLength(2))) }
}

// MARK: - Prep schedule

/// Works out a realistic prep session from each recipe's own hands-on and cooking times.
/// Overlaps only what can really happen at once (the oven running while you work at the stove).
enum PrepScheduler {
    struct Step: Identifiable {
        let id = UUID()
        let start: Int
        let text: String
    }
    struct Schedule {
        var steps: [Step]
        var total: Int
        var handsOn: Int
        var slowCooker: [MealIdea]
        var recipes: [MealIdea]
    }

    static let simpleKey = "prepOneAtATime"

    /// Recipes worth batch-prepping: the first few days' lunches and dinners plus make-ahead breakfasts and snacks.
    static func recipes(for plan: NutritionCoach.MealPlan) -> [MealIdea] {
        let types = plan.slotTypes
        var ids: [String] = []
        for d in plan.days.prefix(3) {
            for (slot, id) in d.enumerated() where slot < types.count {
                let t = types[slot]
                guard let m = meal(id) else { continue }
                if t == "lunch" || t == "dinner" || (m.makeAhead ?? false) { ids.append(id) }
            }
        }
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }.compactMap(meal).filter { ($0.heat ?? "none") != "none" || ($0.makeAhead ?? false) }
    }

    static func meal(_ id: String) -> MealIdea? { CoachLibrary.shared.meals.first { $0.id == id } }

    static func make(_ recipes: [MealIdea], oneAtATime: Bool) -> Schedule {
        let slow = recipes.filter { $0.heat == "slow" }
        let rest = recipes.filter { $0.heat != "slow" }.sorted { $0.cooking > $1.cooking }
        var steps: [Step] = []
        var t = 0                  // her hands-on clock
        var handsOn = 0
        var ovenFree: [Int] = [0, 0]   // two pans fit at once
        var stoveFree: [Int] = [0, 0]  // two burners
        var finishes: [Int] = []

        for m in slow {
            steps.append(Step(start: t, text: "\(m.name): prep and start the slow cooker (\(m.handsOn) min). Ready in about \(m.cooking / 60) hr."))
            t += m.handsOn; handsOn += m.handsOn
        }
        for m in rest {
            steps.append(Step(start: t, text: "\(m.name): prep (\(m.handsOn) min hands-on)."))
            t += m.handsOn; handsOn += m.handsOn
            guard m.cooking > 0 else { finishes.append(t); continue }
            let where_ = m.heat == "oven" ? "in the oven" : m.heat == "fridge" ? "into the fridge" : "on the stove"
            if oneAtATime {
                steps.append(Step(start: t, text: "\(m.name): \(where_) (\(m.cooking) min)."))
                t += m.cooking
                if m.heat == "stove" { handsOn += m.cooking / 2 }
                finishes.append(t)
            } else if m.heat == "oven" || m.heat == "stove" {
                let isOven = m.heat == "oven"
                var free = isOven ? ovenFree : stoveFree
                let i = free[0] <= free[1] ? 0 : 1
                let start = max(t, free[i])
                free[i] = start + m.cooking
                if isOven { ovenFree = free } else { stoveFree = free; handsOn += m.cooking / 3 }
                steps.append(Step(start: start, text: "\(m.name): \(where_) (\(m.cooking) min). Keep going while it cooks."))
                finishes.append(start + m.cooking)
            } else {
                steps.append(Step(start: t, text: "\(m.name): \(where_) (\(m.cooking) min, no watching needed)."))
                finishes.append(t + m.cooking)
            }
        }
        let cooked = max(t, finishes.max() ?? t)
        let portion = 2 * recipes.count + 5
        steps.append(Step(start: cooked, text: "Cool, portion into containers and label them (\(portion) min)."))
        steps.append(Step(start: cooked + portion, text: "Clean up (about 10 min)."))
        handsOn += portion + 10
        return Schedule(steps: steps.sorted { $0.start < $1.start }, total: cooked + portion + 10, handsOn: handsOn,
                        slowCooker: slow, recipes: recipes)
    }

    static func duration(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) hr" : "\(h) hr \(m) min"
    }

    static func clock(_ minutes: Int) -> String { String(format: "%d:%02d", minutes / 60, minutes % 60) }
}

// MARK: - Hub

/// Meal plan, recipes, prep and groceries in one place.
struct MealPlanView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<StoredDoc> { $0.key == "mealPlan" }) private var docs: [StoredDoc]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @State private var section = 0
    @State private var days = 7

    private var plan: NutritionCoach.MealPlan? {
        docs.first.flatMap { try? JSONDecoder().decode(NutritionCoach.MealPlan.self, from: $0.data) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Section", selection: $section) {
                    Text("Week").tag(0)
                    Text("Recipes").tag(1)
                    Text("Prep").tag(2)
                    Text("Groceries").tag(3)
                }
                .pickerStyle(.segmented)
                switch section {
                case 1: RecipeLibrary(profile: profile, plan: plan, save: save)
                case 2:
                    if let plan { PrepSection(plan: plan) } else { empty }
                case 3:
                    if let plan { GrocerySection(plan: plan, save: save) } else { empty }
                default:
                    if let plan { WeekSection(profile: profile, plan: plan, save: save, rebuild: build) } else { empty }
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Meal plan")
        .toolbar {
            if let plan, section == 3 {
                ToolbarItem(placement: .primaryAction) {
                    ShareLink(item: GrocerySection.shareText(plan)) { Label("Share", systemImage: "square.and.arrow.up") }
                }
            }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Plan your meals").font(.title3.weight(.bold))
            Text("Balance picks simple meals that fit your \(NoNumbers.isOn ? "portions" : "calories, protein") and food preferences, then builds a prep schedule and grocery list.")
                .font(.subheadline).foregroundStyle(.secondary)
            PickerCard(title: "How many days?", options: [3, 5, 7], label: { "\($0) days" }, selection: $days)
            Button("Build my meal plan") { build() }.buttonStyle(.primary)
        }
        .card()
    }

    private func build() {
        let t = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        let p = NutritionCoach.makeMealPlan(days: plan?.days.count ?? days, calories: t.calories, assessment: profile.assessment, keeping: plan)
        save(p)
        Haptics.success()
    }

    private func save(_ p: NutritionCoach.MealPlan) {
        DocStore.save(p, key: NutritionCoach.MealPlan.storeKey, in: context)
        try? context.save()
    }
}

// MARK: - Week

private struct WeekSection: View {
    let profile: UserProfile
    let plan: NutritionCoach.MealPlan
    var save: (NutritionCoach.MealPlan) -> Void
    var rebuild: () -> Void
    @Environment(\.modelContext) private var context
    @State private var showing: MealIdea?
    @State private var editBudget = false
    @State private var toast: String?
    @AppStorage(GroceryPrices.budgetKey) private var budget: Double = 0

    var body: some View {
        let all = plan.days.flatMap { $0 }.compactMap(PrepScheduler.meal)
        let cost = all.reduce(0) { $0 + GroceryPrices.cost($1) }
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("This plan").font(.headline)
                    Spacer()
                    if !NoNumbers.isOn {
                        Text("Avg \(Int(all.reduce(0) { $0 + $1.kcal } / Double(max(1, plan.days.count))).formatted()) cal · \(Int(all.reduce(0) { $0 + $1.protein } / Double(max(1, plan.days.count)))) g protein / day")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                if GroceryPrices.isOn {
                    HStack {
                        Text("Est. groceries").font(.subheadline)
                        Spacer()
                        Button { editBudget = true } label: {
                            Text(budget > 0 ? "\(GroceryPrices.money(cost)) of \(GroceryPrices.money(budget)) budget" : "\(GroceryPrices.money(cost)) · Set a budget")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    if budget > 0 {
                        ProgressView(value: min(cost / budget, 1)).tint(cost > budget ? .orange : Color.brand)
                        if cost > budget {
                            Text("Over budget. Rebuild picks cheaper meals, or swap a pricier one.").font(.caption).foregroundStyle(.orange)
                        }
                    }
                }
            }
            .card()

            ForEach(Array(plan.days.enumerated()), id: \.offset) { d, ids in
                dayCard(d, ids)
            }
            Button("Rebuild plan (keeps locked meals)") { rebuild() }.buttonStyle(.soft).frame(maxWidth: .infinity)
            Text("Tap a meal for the recipe. Use ⋯ to swap, lock or log it.").font(.caption).foregroundStyle(.secondary)
        }
        .sheet(item: $showing) { m in NavigationStack { MealIdeaView(meal: m) } }
        .sheet(isPresented: $editBudget) { BudgetSheet().presentationDetents([.height(320)]) }
        .overlay(alignment: .bottom) {
            if let toast {
                Label(toast, systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
            }
        }
        .animation(.snappy, value: toast)
    }

    private func dayCard(_ d: Int, _ ids: [String]) -> some View {
        let meals = ids.compactMap(PrepScheduler.meal)
        let date = Calendar.current.date(byAdding: .day, value: d, to: plan.createdAt.startOfDay) ?? Date()
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(date.formatted(.dateTime.weekday(.wide))).font(.headline)
                Spacer()
                Text([NoNumbers.isOn ? nil : "\(Int(meals.reduce(0) { $0 + $1.kcal })) cal",
                      GroceryPrices.isOn ? GroceryPrices.money(meals.reduce(0) { $0 + GroceryPrices.cost($1) }) : nil]
                    .compactMap { $0 }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(ids.enumerated()), id: \.offset) { slot, id in
                if let m = PrepScheduler.meal(id) { row(d, slot, m) }
            }
        }
        .card()
    }

    private func row(_ d: Int, _ slot: Int, _ m: MealIdea) -> some View {
        let locked = plan.locked?.contains("\(d):\(slot)") == true
        let type = slot < plan.slotTypes.count ? plan.slotTypes[slot] : ""
        return HStack(spacing: 8) {
            Button { showing = m } label: {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if locked { Image(systemName: "lock.fill").font(.caption2).foregroundStyle(.secondary) }
                        Text(m.name).font(.subheadline).foregroundStyle(.primary).lineLimit(1)
                    }
                    Text([type.capitalized, NoNumbers.isOn ? nil : "\(Int(m.kcal)) cal",
                          GroceryPrices.isOn ? GroceryPrices.money(GroceryPrices.cost(m)) : nil].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                Button("Swap for another \(type)", systemImage: "arrow.triangle.2.circlepath") { swap(d, slot, type: type) }
                Button(locked ? "Unlock" : "Lock (keep when rebuilding)", systemImage: locked ? "lock.open" : "lock") { toggleLock(d, slot) }
                Button("Log 1 serving now", systemImage: "plus.circle") { log(m, type: type) }
            } label: {
                Image(systemName: "ellipsis").frame(width: 36, height: 36)
            }
            .accessibilityLabel("Options for \(m.name)")
        }
        .padding(.vertical, 2)
    }

    private func swap(_ d: Int, _ slot: Int, type: String) {
        var p = plan
        let current = p.days[d][slot]
        let cur = PrepScheduler.meal(current)
        let pool = CoachLibrary.shared.meals.filter { $0.fits(profile.assessment) && $0.types.contains(type) && !p.days[d].contains($0.id) }
        let target = cur?.kcal ?? 400
        let options = pool.sorted { abs($0.kcal - target) < abs($1.kcal - target) }.prefix(6)
        guard let pick = options.randomElement() else { return }
        p.days[d][slot] = pick.id
        save(p)
        Haptics.tap()
    }

    private func toggleLock(_ d: Int, _ slot: Int) {
        var p = plan
        var l = p.locked ?? []
        l.toggle("\(d):\(slot)")
        p.locked = l
        save(p)
    }

    private func log(_ m: MealIdea, type: String) {
        let meal: Meal = type == "breakfast" ? .breakfast : type == "lunch" ? .lunch : type == "dinner" ? .dinner : .snacks
        MealIdeaView.log(m, servings: 1, meal: meal, in: context)
        toast = "\(m.name) logged"
        Task { try? await Task.sleep(for: .seconds(2)); toast = nil }
    }
}

private struct BudgetSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GroceryPrices.budgetKey) private var budget: Double = 0
    @State private var value: Double = 70

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text(GroceryPrices.money(value)).font(.largeTitle.weight(.bold))
                Stepper("Weekly budget", value: $value, in: 20...400, step: 5).labelsHidden()
                Text("Meal plans favor cheaper meals when you set a budget. Prices are estimates.").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Save budget") { budget = value; dismiss() }.buttonStyle(.primary)
                if budget > 0 { Button("Remove budget", role: .destructive) { budget = 0; dismiss() } }
            }
            .padding(20)
            .navigationTitle("Weekly grocery budget")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { if budget > 0 { value = budget } }
        }
    }
}

// MARK: - Recipes

private struct RecipeLibrary: View {
    let profile: UserProfile
    let plan: NutritionCoach.MealPlan?
    var save: (NutritionCoach.MealPlan) -> Void
    @State private var query = ""
    @State private var type = "dinner"
    @State private var cheap = false
    @State private var quick = false
    @State private var protein = false
    @State private var veg = false
    @State private var showing: MealIdea?

    private var results: [MealIdea] {
        CoachLibrary.shared.meals.filter { m in
            (query.isEmpty ? m.types.contains(type) : m.name.localizedCaseInsensitiveContains(query) || m.ing.contains { $0.n.localizedCaseInsensitiveContains(query) })
            && (!cheap || GroceryPrices.cost(m) < 3)
            && (!quick || m.minutes <= 20)
            && (!protein || m.protein >= 25)
            && (!veg || m.diet == "vegetarian" || m.diet == "vegan")
            && m.fits(profile.assessment)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Search \(CoachLibrary.shared.meals.count) recipes", text: $query)
                .padding(12).background(Color.card, in: Capsule())
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(["breakfast", "lunch", "dinner", "snack"], id: \.self) { t in chip(t.capitalized, type == t && query.isEmpty) { type = t; query = "" } }
                    if GroceryPrices.isOn { chip("Under $3", cheap) { cheap.toggle() } }
                    chip("Under 20 min", quick) { quick.toggle() }
                    chip("High protein", protein) { protein.toggle() }
                    chip("Vegetarian", veg) { veg.toggle() }
                }
            }
            .scrollIndicators(.hidden)
            if results.isEmpty {
                Text("No recipes match. Try fewer filters.").font(.subheadline).foregroundStyle(.secondary).card()
            }
            ForEach(results) { m in
                Button { showing = m } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(m.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        Text([NoNumbers.isOn ? nil : "\(Int(m.kcal)) cal · \(Int(m.protein)) g protein", "\(m.minutes) min",
                              GroceryPrices.isOn ? GroceryPrices.money(GroceryPrices.cost(m)) : nil].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                        HStack(spacing: 4) {
                            ForEach(tags(m), id: \.self) { t in
                                Text(t).font(.caption2.weight(.bold)).foregroundStyle(Color.brand)
                                    .padding(.horizontal, 6).padding(.vertical, 2).background(Color.brand.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card(padding: 12)
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(item: $showing) { m in NavigationStack { MealIdeaView(meal: m, plan: plan, savePlan: save) } }
    }

    private func tags(_ m: MealIdea) -> [String] {
        var t: [String] = []
        if m.budget { t.append("Budget") }
        if m.makeAhead == true { t.append("Make ahead") }
        if m.freezes == true { t.append("Freezes well") }
        if m.minutes <= 15 { t.append("Quick") }
        return Array(t.prefix(3))
    }

    private func chip(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .foregroundStyle(on ? Color.white : Color.primary)
                .background(on ? Color.brand : Color.card, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Prep

private struct PrepSection: View {
    let plan: NutritionCoach.MealPlan
    @AppStorage(PrepScheduler.simpleKey) private var oneAtATime = false
    @State private var done: Set<Int> = []

    var body: some View {
        let recipes = PrepScheduler.recipes(for: plan)
        let s = PrepScheduler.make(recipes, oneAtATime: oneAtATime)
        VStack(alignment: .leading, spacing: 12) {
            if recipes.isEmpty {
                Text("Nothing in the first few days needs cooking ahead. Pick some dinners or lunches to prep.").font(.subheadline).foregroundStyle(.secondary).card()
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Prep session · about \(PrepScheduler.duration(s.total)) total").font(.headline)
                    Text("\(PrepScheduler.duration(s.handsOn)) hands-on. Covers \(recipes.count) recipes for the first 3 days.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Toggle("One thing at a time", isOn: $oneAtATime).font(.subheadline)
                    Text(oneAtATime ? "Simpler: finish each recipe before starting the next. Takes longer." : "Faster: keeps working while things are in the oven or on the stove.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .card()
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(s.steps.enumerated()), id: \.offset) { i, step in
                        Button { done.toggle(i) } label: {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: done.contains(i) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(done.contains(i) ? Color.positive : Color.secondary)
                                Text(PrepScheduler.clock(step.start)).font(.caption.monospacedDigit().weight(.bold)).foregroundStyle(.secondary).frame(width: 38, alignment: .leading)
                                Text(step.text).font(.subheadline).foregroundStyle(done.contains(i) ? Color.secondary : Color.primary)
                                    .strikethrough(done.contains(i)).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider()
                    }
                }
                .card()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Storage").font(.headline)
                    Text("Fridge 3–4 days. Freeze anything for later in the week and thaw it in the fridge overnight.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    let frozen = recipes.filter { $0.freezes == true }.map(\.name)
                    if !frozen.isEmpty { Text("Freezes well: \(frozen.joined(separator: ", ")).").font(.caption).foregroundStyle(.secondary) }
                }
                .card()
                Text("Times come from each recipe's hands-on and cooking time, plus portioning and cleanup.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Groceries

private struct GrocerySection: View {
    let plan: NutritionCoach.MealPlan
    var save: (NutritionCoach.MealPlan) -> Void
    @AppStorage(GroceryPrices.infoSeenKey) private var infoSeen = false
    @State private var editing: NutritionCoach.GroceryItem?
    @State private var refresh = 0

    var body: some View {
        let sections = NutritionCoach.groceryList(plan)
        let total = sections.flatMap(\.items).reduce(0) { $0 + GroceryPrices.unitPrice($1.name, $1.unit) * $1.quantity }
        VStack(alignment: .leading, spacing: 12) {
            if GroceryPrices.isOn && !infoSeen {
                VStack(alignment: .leading, spacing: 6) {
                    Label("About these prices", systemImage: "info.circle").font(.headline)
                    Text("Prices are typical US grocery prices, so yours may differ. Tap any price to set what you actually pay and Balance remembers it. You can turn prices off in Settings › Macros.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button("Got it") { infoSeen = true }.font(.subheadline.weight(.semibold))
                }
                .card()
            }
            if GroceryPrices.isOn {
                HStack {
                    Text("Est. total").font(.headline)
                    Spacer()
                    Text(GroceryPrices.money(total)).font(.headline)
                }
                .card()
            }
            ForEach(sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(NutritionCoach.aisleName(section.aisle)).font(.headline)
                    ForEach(section.items) { item in
                        let checked = plan.checked.contains(item.id)
                        HStack {
                            Button { toggle(item.id) } label: {
                                HStack {
                                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(checked ? Color.positive : Color.secondary)
                                    Text(item.name).font(.subheadline).strikethrough(checked).foregroundStyle(checked ? Color.secondary : Color.primary)
                                    Spacer()
                                    Text(NutritionCoach.quantityText(item)).font(.subheadline).foregroundStyle(.secondary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if GroceryPrices.isOn {
                                Button { editing = item } label: {
                                    Text(GroceryPrices.money(GroceryPrices.unitPrice(item.name, item.unit) * item.quantity))
                                        .font(.subheadline.monospacedDigit()).frame(minWidth: 58, alignment: .trailing)
                                }
                                .accessibilityLabel("Price for \(item.name). Tap to change.")
                            }
                        }
                    }
                }
                .card()
            }
            Text("Share sends this list to Notes, Messages or Reminders.").font(.caption).foregroundStyle(.secondary)
        }
        .id(refresh)
        .sheet(item: $editing) { item in PriceSheet(item: item) { refresh += 1 }.presentationDetents([.height(320)]) }
    }

    private func toggle(_ id: String) {
        var p = plan
        p.checked.toggle(id)
        save(p)
    }

    static func shareText(_ plan: NutritionCoach.MealPlan) -> String {
        var lines = ["Grocery list (Balance)"]
        for s in NutritionCoach.groceryList(plan) {
            lines.append("")
            lines.append(NutritionCoach.aisleName(s.aisle))
            for i in s.items where !plan.checked.contains(i.id) {
                lines.append("☐ \(i.name): \(NutritionCoach.quantityText(i))")
            }
        }
        return lines.joined(separator: "\n")
    }
}

private struct PriceSheet: View {
    let item: NutritionCoach.GroceryItem
    var saved: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var price: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Price", value: $price, format: .currency(code: "USD")).keyboardType(.decimalPad)
                } header: {
                    Text("Price per \(item.unit)")
                } footer: {
                    Text("Typical price: \(GroceryPrices.money(GroceryPrices.overrides[GroceryPrices.key(item.name, item.unit)] == nil ? GroceryPrices.unitPrice(item.name, item.unit) : price)) per \(item.unit). Your price is used in every plan from now on.")
                }
                Section {
                    Button("Use typical price") {
                        var o = GroceryPrices.overrides
                        o[GroceryPrices.key(item.name, item.unit)] = nil
                        GroceryPrices.overrides = o
                        saved(); dismiss()
                    }
                }
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        var o = GroceryPrices.overrides
                        o[GroceryPrices.key(item.name, item.unit)] = max(0, price)
                        GroceryPrices.overrides = o
                        saved(); dismiss()
                    }
                }
            }
            .onAppear { price = GroceryPrices.unitPrice(item.name, item.unit) }
        }
    }
}
