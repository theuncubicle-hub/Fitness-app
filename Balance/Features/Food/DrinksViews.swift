import SwiftData
import SwiftUI
import UIKit

// MARK: - Water

/// Her daily water goal and helpers, in fluid ounces.
enum WaterGoal {
    static let key = "waterGoalOz"

    /// Saved goal, or one worked out from her weight (about half her body weight in pounds, as ounces).
    static func oz(weightKg: Double?) -> Double {
        let saved = UserDefaults.standard.double(forKey: key)
        if saved > 0 { return saved }
        let lb = (weightKg ?? 70) * 2.2046
        return min(120, max(48, (lb * 0.5 / 8).rounded() * 8))
    }

    static func set(_ oz: Double) { UserDefaults.standard.set(oz, forKey: key) }

    static func total(_ entries: [WaterEntry], on day: Date = Date()) -> Double {
        entries.filter { Calendar.current.isDate($0.date, inSameDayAs: day) }.reduce(0) { $0 + $1.oz }
    }

    /// Days in a row (ending today or yesterday) she hit her goal.
    static func streak(_ entries: [WaterEntry], goal: Double) -> Int {
        let cal = Calendar.current
        var byDay: [Date: Double] = [:]
        for e in entries { byDay[cal.startOfDay(for: e.date), default: 0] += e.oz }
        var day = cal.startOfDay(for: Date())
        if (byDay[day] ?? 0) < goal { day = day.adding(days: -1) }
        var n = 0
        while (byDay[day] ?? 0) >= goal { n += 1; day = day.adding(days: -1) }
        return n
    }

    static func label(_ oz: Double, metric: Bool) -> String {
        metric ? "\(Int((oz * 29.5735 / 10).rounded() * 10)) ml" : "\(oz.clean) oz"
    }
}

/// Today's water: cups filled toward the goal, with quick add.
struct WaterCard: View {
    let metric: Bool
    let weightKg: Double?
    @Environment(\.modelContext) private var context
    @Query(sort: \WaterEntry.date, order: .reverse) private var entries: [WaterEntry]
    @State private var custom = false
    @State private var editGoal = false

    var body: some View {
        let goal = WaterGoal.oz(weightKg: weightKg)
        let drank = WaterGoal.total(entries)
        let cups = max(1, Int((goal / 8).rounded()))
        let filled = Int((drank / 8).rounded(.down))
        let streak = WaterGoal.streak(entries, goal: goal)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Water", systemImage: "drop.fill").font(.headline).foregroundStyle(Color(uiColor: UIColor(hex: 0x3B8FD9)))
                Spacer()
                Text("\(min(filled, 99)) of \(cups) cups · \(WaterGoal.label(drank, metric: metric)) of \(WaterGoal.label(goal, metric: metric))")
                    .font(.caption).foregroundStyle(.secondary)
                Menu {
                    Button("Change daily goal", systemImage: "target") { editGoal = true }
                    if let last = entries.first, Calendar.current.isDateInToday(last.date) {
                        Button("Undo last (\(WaterGoal.label(last.oz, metric: metric)))", systemImage: "arrow.uturn.backward") {
                            context.delete(last)
                            WaterReminders.refresh()
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 32, height: 32)
                }
                .accessibilityLabel("Water options")
            }
            HStack(spacing: 5) {
                ForEach(0..<cups, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(i < filled ? Color(uiColor: UIColor(hex: 0x3B8FD9)) : Color(uiColor: UIColor(hex: 0x3B8FD9)).opacity(0.14))
                        .frame(height: 30)
                }
            }
            .accessibilityElement()
            .accessibilityLabel("\(filled) of \(cups) cups of water")
            HStack(spacing: 8) {
                quick("+ Cup", detail: metric ? "240 ml" : "8 oz", oz: 8, primary: true)
                quick("+ Bottle", detail: metric ? "500 ml" : "16.9 oz", oz: 16.9, primary: false)
                Button { custom = true } label: {
                    Text("Custom").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(.primary).background(Color.cardRaised, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            if streak > 1 {
                Text("🔥 \(streak)-day streak").font(.caption).foregroundStyle(.secondary)
            } else if drank >= goal {
                Text("Goal reached today. Nice work.").font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
        .sheet(isPresented: $custom) { WaterAmountView(metric: metric).presentationDetents([.height(280)]) }
        .sheet(isPresented: $editGoal) { WaterGoalView(metric: metric, weightKg: weightKg).presentationDetents([.height(300)]) }
    }

    private func quick(_ title: String, detail: String, oz: Double, primary: Bool) -> some View {
        Button { add(oz) } label: {
            VStack(spacing: 0) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.caption2)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .foregroundStyle(primary ? .white : Color(uiColor: UIColor(hex: 0x1D5E99)))
            .background(primary ? Color(uiColor: UIColor(hex: 0x3B8FD9)) : Color(uiColor: UIColor(hex: 0x3B8FD9)).opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add \(detail) of water")
    }

    private func add(_ oz: Double) {
        context.insert(WaterEntry(oz: oz))
        try? context.save()
        Haptics.tap()
        WaterReminders.refresh()
    }
}

struct WaterAmountView: View {
    let metric: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var amount: Double = 12

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Text(WaterGoal.label(amount, metric: metric)).font(.largeTitle.weight(.bold)).contentTransition(.numericText())
                Stepper("Amount", value: $amount, in: 2...64, step: metric ? 1.69 : 2).labelsHidden()
                Button("Add water") {
                    context.insert(WaterEntry(oz: amount))
                    try? context.save()
                    WaterReminders.refresh()
                    Haptics.success()
                    dismiss()
                }
                .buttonStyle(.primary)
            }
            .padding(20)
            .navigationTitle("Add water")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct WaterGoalView: View {
    let metric: Bool
    let weightKg: Double?
    @Environment(\.dismiss) private var dismiss
    @State private var goal: Double = 64

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Text(WaterGoal.label(goal, metric: metric)).font(.largeTitle.weight(.bold))
                Text("\(Int(goal / 8)) cups a day").foregroundStyle(.secondary)
                Stepper("Goal", value: $goal, in: 32...160, step: 8).labelsHidden()
                Text("A common starting point is about half your body weight (in pounds) in ounces. Drink more on hot days and workout days.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Save") { WaterGoal.set(goal); WaterReminders.refresh(); dismiss() }.buttonStyle(.primary)
            }
            .padding(20)
            .navigationTitle("Daily water goal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { goal = WaterGoal.oz(weightKg: weightKg) }
        }
    }
}

// MARK: - Drinks hub

/// One place for every drink: today's totals, one-tap recents and a tile per kind.
struct DrinksHubView: View {
    let meal: Meal
    let day: Date
    var metric = false
    var onLogged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var todays: [FoodEntry]
    @Query(sort: \FoodEntry.loggedAt, order: .reverse) private var recentAll: [FoodEntry]
    @State private var building: DrinkKind?
    @State private var coffeeChoice = false
    @State private var showCoffeeShops = false
    @State private var showHomeCoffee = false
    @State private var showWater = false
    @State private var toast: String?

    init(meal: Meal, day: Date, metric: Bool = false, onLogged: @escaping () -> Void = {}) {
        self.meal = meal
        self.day = day
        self.metric = metric
        self.onLogged = onLogged
        let start = day.startOfDay
        let end = start.adding(days: 1)
        _todays = Query(filter: #Predicate<FoodEntry> { $0.day >= start && $0.day < end && $0.drinkKind != "" })
        var recent = FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.drinkKind != "" }, sortBy: [SortDescriptor(\.loggedAt, order: .reverse)])
        recent.fetchLimit = 60
        _recentAll = Query(recent)
    }

    private var recents: [FoodEntry] {
        var seen = Set<String>()
        return recentAll.filter { seen.insert($0.name + $0.amountLabel).inserted }.prefix(4).map { $0 }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    totals
                    if !recents.isEmpty {
                        Text("RECENT · ONE TAP").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(recents) { e in
                                    Button { relog(e) } label: {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(e.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                            Text(e.amountLabel).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                        }
                                        .padding(.horizontal, 12).padding(.vertical, 8)
                                        .background(Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(DrinkKind.allCases) { k in tile(k) }
                    }
                }
                .padding(Metrics.gutter)
            }
            .screenBackground()
            .navigationTitle("Drinks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(item: $building) { k in
                DrinkBuilderSheet(kind: k, meal: meal, day: day) { name in
                    onLogged()
                    show("\(name) logged")
                }
            }
            .sheet(isPresented: $showCoffeeShops) { CoffeeShopsView(meal: meal, day: day) { onLogged(); show("Coffee logged") } }
            .sheet(isPresented: $showHomeCoffee) { HomeCoffeeView(meal: meal, day: day) { onLogged(); show("Coffee logged") } }
            .sheet(isPresented: $showWater) { WaterAmountView(metric: metric).presentationDetents([.height(280)]) }
            .confirmationDialog("Coffee", isPresented: $coffeeChoice) {
                Button("From a coffee shop") { showCoffeeShops = true }
                Button("Made at home") { showHomeCoffee = true }
            }
            .overlay(alignment: .bottom) {
                if let toast {
                    Label(toast, systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: toast)
        }
    }

    private var totals: some View {
        let kcal = todays.reduce(0) { $0 + $1.kcal }
        let sugar = todays.reduce(0) { $0 + $1.sugar }
        let caffeine = todays.reduce(0) { $0 + $1.caffeineMg }
        let alcohol = todays.reduce(0) { $0 + $1.standardDrinks }
        return HStack {
            stat(kcal.whole, "cal from drinks")
            stat("\(sugar.whole) g", "sugar")
            stat("\(caffeine.whole) mg", "caffeine")
            stat(alcohol.clean, alcohol == 1 ? "standard drink" : "standard drinks")
        }
        .card(padding: 12)
    }

    private func stat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(.headline)
            Text(l).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func tile(_ k: DrinkKind) -> some View {
        Button {
            switch k {
            case .coffee: coffeeChoice = true
            case .water: showWater = true
            default: building = k
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: k.symbol).font(.title2).foregroundStyle(Color(uiColor: UIColor(hex: k.colorHex)))
                Text(k.label).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                Text(k.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
            .padding(14)
            .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func relog(_ old: FoodEntry) {
        let e = FoodEntry(day: day, meal: meal)
        e.foodKey = old.foodKey; e.name = old.name; e.brand = old.brand
        e.amountLabel = old.amountLabel; e.multiplier = old.multiplier
        e.kcal = old.kcal; e.protein = old.protein; e.carbs = old.carbs; e.fat = old.fat
        e.fiber = old.fiber; e.sugar = old.sugar; e.sodiumMg = old.sodiumMg
        e.drinkKind = old.drinkKind; e.caffeineMg = old.caffeineMg; e.standardDrinks = old.standardDrinks
        context.insert(e)
        HealthManager.shared.save(food: e)
        try? context.save()
        Haptics.success()
        onLogged()
        show("\(old.name) logged")
    }

    private func show(_ text: String) {
        toast = text
        Task { try? await Task.sleep(for: .seconds(2)); if toast == text { toast = nil } }
    }
}

/// Type → option → size → how many, with calories, sugar, caffeine and standard drinks.
struct DrinkBuilderSheet: View {
    let kind: DrinkKind
    let meal: Meal
    let day: Date
    var onLogged: (String) -> Void = { _ in }
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var groupIndex = 0
    @State private var optionID: String?
    @State private var sizeIndex = 0
    @State private var count = 1
    @State private var showScanner = false

    private var groups: [DrinkGroup] { kind.groups }
    private var group: DrinkGroup? { groups.indices.contains(groupIndex) ? groups[groupIndex] : nil }
    private var option: DrinkOption? { group?.options.first { $0.id == optionID } ?? group?.options.first }
    private var oz: Double { group.map { $0.sizes.indices.contains(sizeIndex) ? $0.sizes[sizeIndex].1 : $0.sizes[0].1 } ?? 12 }

    var body: some View {
        NavigationStack {
            Form {
                if groups.count > 1 {
                    Section(kind.groupsTitle) {
                        Picker(kind.groupsTitle, selection: $groupIndex) {
                            ForEach(groups.indices, id: \.self) { i in Text(groups[i].name).tag(i) }
                        }
                        .pickerStyle(.menu)
                    }
                }
                if let group {
                    Section(groups.count > 1 ? "Style" : "Kind") {
                        ForEach(group.options) { o in
                            Button { optionID = o.id } label: {
                                HStack {
                                    Text(o.name).foregroundStyle(.primary)
                                    Spacer()
                                    if (option?.id ?? "") == o.id { Image(systemName: "checkmark").foregroundStyle(Color.brand).fontWeight(.semibold) }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Section("Size") {
                        if !(option?.perServing ?? false) {
                            Picker("Size", selection: $sizeIndex) {
                                ForEach(group.sizes.indices, id: \.self) { i in Text(group.sizes[i].0).tag(i) }
                            }
                        }
                        Stepper("How many: \(count)", value: $count, in: 1...12)
                    }
                }
                if let option { summary(option) }
                Section {
                    Button { showScanner = true } label: { Label("Scan the can or bottle for its exact label", systemImage: "barcode.viewfinder") }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(kind.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Log") { log() }.fontWeight(.semibold).disabled(option == nil) }
            }
            .onChange(of: groupIndex) { _, _ in
                optionID = nil
                sizeIndex = group?.defaultSize ?? 0
            }
            .onAppear { sizeIndex = group?.defaultSize ?? 0 }
            .sheet(isPresented: $showScanner) {
                BarcodeLookupView { found in
                    showScanner = false
                    logScanned(found)
                }
            }
        }
    }

    private func summary(_ o: DrinkOption) -> some View {
        let n = o.scaled(oz: oz)
        let c = Double(count)
        return Section {
            HStack {
                StatValue(value: (n.kcal * c).whole, caption: "Cal")
                Spacer()
                StatValue(value: "\((n.sugar * c).whole) g", caption: "Sugar")
                Spacer()
                StatValue(value: "\((n.carbs * c).whole) g", caption: "Carbs")
                if n.caffeine > 0 { Spacer(); StatValue(value: "\((n.caffeine * c).whole) mg", caption: "Caffeine") }
                if n.alcohol > 0 { Spacer(); StatValue(value: (n.alcohol * c).clean, caption: "Std drinks") }
            }
            if kind == .alcohol && n.alcohol * c >= 4 {
                Label("That's a lot in one sitting. Pace yourself and have water in between.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } footer: {
            Text("Typical values for this kind of drink. Scan the label for an exact brand.")
        }
    }

    private func log() {
        guard let o = option else { return }
        let n = o.scaled(oz: oz)
        let c = Double(count)
        let sizeName = o.perServing ? "" : (group?.sizes.indices.contains(sizeIndex) == true ? group!.sizes[sizeIndex].0 : "")
        let label = [count > 1 ? "\(count) ×" : nil, sizeName.isEmpty ? (o.perServing ? "1 drink" : nil) : sizeName.lowercased()]
            .compactMap { $0 }.joined(separator: " ")
        let name = o.name.components(separatedBy: " (").first ?? o.name
        let draft = FoodDraft(key: "drink-\(o.id)-\(oz.clean)", name: name, source: .custom, baseLabel: label, baseGrams: nil,
                              kcal: (n.kcal * c).rounded(), protein: (n.protein * c).rounded(toPlaces: 1), carbs: (n.carbs * c).rounded(toPlaces: 1),
                              fat: (n.fat * c).rounded(toPlaces: 1), sugar: (n.sugar * c).rounded(toPlaces: 1))
        let entry = FoodLog.log(draft, multiplier: 1, amountLabel: label, meal: meal, day: day, in: context)
        entry.drinkKind = kind.rawValue
        entry.caffeineMg = (n.caffeine * c).rounded()
        entry.standardDrinks = (n.alcohol * c).rounded(toPlaces: 1)
        try? context.save()
        Haptics.success()
        onLogged(name)
        dismiss()
    }

    private func logScanned(_ draft: FoodDraft) {
        let entry = FoodLog.log(draft, multiplier: Double(count), amountLabel: count > 1 ? "\(count) × \(draft.baseLabel)" : draft.baseLabel,
                                meal: meal, day: day, in: context)
        entry.drinkKind = kind.rawValue
        if let o = option {
            // Labels rarely list caffeine or alcohol; use the typical value for what she picked.
            let n = o.scaled(oz: oz)
            entry.caffeineMg = (n.caffeine * Double(count)).rounded()
            entry.standardDrinks = (n.alcohol * Double(count)).rounded(toPlaces: 1)
        }
        try? context.save()
        Haptics.success()
        onLogged(draft.name)
        dismiss()
    }
}
