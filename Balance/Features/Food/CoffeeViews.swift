import SwiftData
import SwiftUI

/// Coffee shops: pick a chain, then a drink or food item.
struct CoffeeShopsView: View {
    let meal: Meal
    let day: Date
    var onLogged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var showHome = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showHome = true } label: {
                        Label("Coffee I made at home", systemImage: "cup.and.saucer.fill")
                    }
                    .listRowBackground(Color.card)
                }
                Section("Coffee shops") {
                    ForEach(CoffeeMenu.chains) { chain in
                        NavigationLink(chain.name) {
                            ChainMenuView(chain: chain, meal: meal, day: day, onLogged: onLogged)
                        }
                        .listRowBackground(Color.card)
                    }
                }
                Section {
                    EmptyView()
                } footer: {
                    Text("Drinks are worked out from each shop's standard recipe, so you can change the size, milk, pumps and toppings. Numbers are close estimates and can differ a little from the shop's own.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Coffee")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $showHome) {
                HomeCoffeeView(meal: meal, day: day) { onLogged() }
            }
        }
    }
}

/// One chain's drinks and food.
struct ChainMenuView: View {
    let chain: CoffeeChain
    let meal: Meal
    let day: Date
    var onLogged: () -> Void
    @Environment(\.modelContext) private var context
    @State private var search = ""
    @State private var building: DrinkOrder?
    @State private var loggedFood: String?

    private var groups: [String] {
        var seen: [String] = []
        for r in chain.menu where !seen.contains(r.group) { seen.append(r.group) }
        return seen
    }

    private func visible(_ name: String) -> Bool {
        let q = FoodSearch.tokens(search)
        guard !q.isEmpty else { return true }
        let words = FoodSearch.tokens(name)
        return q.allSatisfy { t in words.contains { FoodSearch.matches(t, $0) } }
    }

    var body: some View {
        List {
            if let note = chain.note {
                Section { Text(note).font(.footnote).foregroundStyle(.secondary) }.listRowBackground(Color.clear)
            }
            ForEach(groups, id: \.self) { group in
                let drinks = chain.menu.filter { $0.group == group && visible($0.name + " " + $0.aliases.joined(separator: " ")) }
                if !drinks.isEmpty {
                    Section(group) {
                        ForEach(drinks) { recipe in
                            Button {
                                let iced = !recipe.hot
                                building = CoffeeMenu.standardOrder(chain: chain, recipe: recipe, size: chain.everydaySize, iced: iced)
                            } label: {
                                HStack {
                                    Text(recipe.name).foregroundStyle(.primary)
                                    Spacer()
                                    let o = CoffeeMenu.standardOrder(chain: chain, recipe: recipe, size: chain.everydaySize, iced: !recipe.hot)
                                    Text("\(CoffeeMenu.nutrition(o).kcal.whole) cal").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .listRowBackground(Color.card)
                        }
                    }
                }
            }
            let food = chain.food.filter { visible($0.name) }
            if !food.isEmpty {
                Section("Food") {
                    ForEach(food) { f in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(f.name)
                                Text("\(f.kcal.whole) cal · \(f.protein.whole) g protein").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                FoodLog.log(CoffeeMenu.draft(food: f, chain: chain), multiplier: 1, amountLabel: "1 item", meal: meal, day: day, in: context)
                                Haptics.success()
                                loggedFood = f.name
                                onLogged()
                            } label: {
                                Image(systemName: loggedFood == f.name ? "checkmark" : "plus")
                                    .font(.footnote.weight(.bold))
                                    .frame(width: 30, height: 30)
                                    .background(Color.brand.opacity(0.12), in: Circle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Log \(f.name)")
                        }
                        .listRowBackground(Color.card)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $search, prompt: "Search \(chain.name)")
        .navigationTitle(chain.name)
        .sheet(item: $building) { order in
            DrinkBuilderView(order: order, meal: meal, day: day) { onLogged() }
        }
    }
}

extension DrinkOrder: Identifiable {
    var id: String { "\(chainID)-\(recipeID)-\(size)-\(iced)" }
}

/// Change size, temperature, milk, pumps, shots and toppings, then log.
struct DrinkBuilderView: View {
    @State var order: DrinkOrder
    let meal: Meal
    let day: Date
    var onLogged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var saveFavorite = true

    private var chain: CoffeeChain? { CoffeeMenu.chain(order.chainID) }
    private var recipe: DrinkRecipe? { chain?.menu.first { $0.id == order.recipeID } }
    private var nutrition: Nutrients { CoffeeMenu.nutrition(order) }

    var body: some View {
        NavigationStack {
            Form {
                if let chain, let recipe {
                    headerSection(chain, recipe)
                    sizeSection(chain, recipe)
                    milkSection(recipe)
                    flavorSection
                    extrasSection(recipe)
                    saveSection
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Your drink")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log") { log() }.fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: Sections (split up so the compiler can check them quickly)

    @ViewBuilder private func headerSection(_ chain: CoffeeChain, _ recipe: DrinkRecipe) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(CoffeeMenu.title(order)).font(.title3.weight(.bold))
                Text(chain.name).foregroundStyle(.secondary)
                HStack(spacing: 18) {
                    StatValue(value: nutrition.kcal.whole, caption: "Cal")
                    StatValue(value: "\(nutrition.protein.whole) g", caption: "Protein")
                    StatValue(value: "\(nutrition.carbs.whole) g", caption: "Carbs")
                    StatValue(value: "\(nutrition.fat.whole) g", caption: "Fat")
                    StatValue(value: "\(nutrition.sugar.whole) g", caption: "Sugar")
                }
                .padding(.top, 4)
                Text("Estimated from the standard recipe.").font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func sizeSection(_ chain: CoffeeChain, _ recipe: DrinkRecipe) -> some View {
        Section("Size") {
            if recipe.hot && recipe.iced {
                Picker("Temperature", selection: Binding(get: { order.iced }, set: { setIced($0, chain: chain, recipe: recipe) })) {
                    Text("Hot").tag(false)
                    Text("Iced").tag(true)
                }
                .pickerStyle(.segmented)
            }
            let sizes = CoffeeMenu.sizes(for: recipe, chain: chain, iced: order.iced)
            Picker("Size", selection: Binding(get: { order.size }, set: { setSize($0, chain: chain, recipe: recipe) })) {
                ForEach(sizes) { s in
                    Text("\(s.name) (\((s.oz(iced: order.iced) ?? 0).clean) oz)").tag(s.name)
                }
            }
        }
    }

    @ViewBuilder private func milkSection(_ recipe: DrinkRecipe) -> some View {
        Section("Milk") {
            Picker("Milk", selection: $order.milk) {
                ForEach(Milk.allCases) { Text($0.label).tag($0) }
            }
            if !CoffeeMenu.usesMilk(recipe.base) {
                Stepper("Splash: \(order.extraMilkOz.clean) oz", value: $order.extraMilkOz, in: 0...8, step: 0.5)
            }
        }
    }

    @ViewBuilder private var flavorSection: some View {
        Section("Flavors") {
            ForEach(flavorList) { f in
                Stepper("\(f.label): \(order.pumps[f] ?? 0) pump\((order.pumps[f] ?? 0) == 1 ? "" : "s")",
                        value: Binding(get: { order.pumps[f] ?? 0 },
                                       set: { order.pumps[f] = $0 == 0 ? nil : $0 }), in: 0...12)
            }
            Menu {
                ForEach(Flavor.allCases.filter { order.pumps[$0] == nil }) { f in
                    Button(f.label) { order.pumps[f] = 1 }
                }
            } label: { Label("Add a flavor", systemImage: "plus") }
            Stepper("Sugar or sweetener packets: \(order.sweetenerPackets)", value: $order.sweetenerPackets, in: 0...8)
        }
    }

    @ViewBuilder private func extrasSection(_ recipe: DrinkRecipe) -> some View {
        Section("Espresso and toppings") {
            if recipe.base != .refresher && recipe.base != .energy && recipe.base != .tea {
                Stepper("Espresso shots: \(order.shots)", value: $order.shots, in: 0...8)
            }
            Toggle("Whipped cream", isOn: $order.whip)
            Toggle("Caramel drizzle", isOn: $order.drizzle)
            Toggle("Sweet cream or cold foam", isOn: $order.sweetCream)
        }
    }

    @ViewBuilder private var saveSection: some View {
        Section {
            Toggle("Save to My foods", isOn: $saveFavorite)
        } footer: {
            Text("Saved drinks come back in one tap from Recent and My foods.")
        }
    }

    /// Flavors in the drink now, in a steady order.
    private var flavorList: [Flavor] {
        Flavor.allCases.filter { order.pumps[$0] != nil }
    }

    private func setIced(_ iced: Bool, chain: CoffeeChain, recipe: DrinkRecipe) {
        let sizes = CoffeeMenu.sizes(for: recipe, chain: chain, iced: iced)
        let size = sizes.first { $0.name == order.size } ?? sizes.first ?? chain.everydaySize
        rebuild(chain: chain, recipe: recipe, size: size, iced: iced)
    }

    private func setSize(_ name: String, chain: CoffeeChain, recipe: DrinkRecipe) {
        guard let size = chain.sizes.first(where: { $0.name == name }) else { return }
        rebuild(chain: chain, recipe: recipe, size: size, iced: order.iced)
    }

    /// Changing size or temperature resets pumps and shots to that size's standard, but keeps her milk and toppings.
    private func rebuild(chain: CoffeeChain, recipe: DrinkRecipe, size: CupSize, iced: Bool) {
        var new = CoffeeMenu.standardOrder(chain: chain, recipe: recipe, size: size, iced: iced)
        new.milk = order.milk
        new.whip = order.whip
        new.drizzle = order.drizzle
        new.sweetCream = order.sweetCream
        new.sweetenerPackets = order.sweetenerPackets
        new.extraMilkOz = order.extraMilkOz
        order = new
    }

    private func log() {
        var draft = CoffeeMenu.draft(order)
        if !saveFavorite { draft.source = .quick }
        let entry = FoodLog.log(draft, multiplier: 1, amountLabel: draft.baseLabel, meal: meal, day: day, in: context)
        entry.drinkKind = DrinkKind.coffee.rawValue
        if let chain, let recipe {
            let oz = chain.sizes.first { $0.name == order.size }?.oz(iced: order.iced) ?? 16
            entry.caffeineMg = DrinkCatalog.coffeeCaffeine(base: recipe.base, oz: oz, shots: order.shots).rounded()
        }
        Haptics.success()
        onLogged()
        dismiss()
    }
}

/// Coffee made at home from store-bought grounds or pods, plus her milk, creamer and sweetener.
struct HomeCoffeeView: View {
    let meal: Meal
    let day: Date
    var onLogged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodItem.lastUsed, order: .reverse) private var savedFoods: [FoodItem]

    @State private var name = "My coffee"
    @State private var cupOz: Double = 12
    @State private var iced = false
    @State private var milk: Milk = .none
    @State private var milkOz: Double = 0
    @State private var creamer: FoodItem?
    @State private var creamerServings: Double = 1
    @State private var sugarTsp: Double = 0
    @State private var syrupPumps = 0
    @State private var showScanner = false

    private var creamers: [FoodItem] {
        savedFoods.filter { $0.source == .barcode || $0.name.lowercased().contains("creamer") || $0.brand.lowercased().contains("coffee mate") }
    }

    private var total: Nutrients {
        var n = Nutrients(kcal: 0.3, carbs: 0.05, protein: 0.03, sodium: 0.6) * (iced ? cupOz * 0.6 : cupOz)
        n = n + milk.perOz * milkOz
        if let c = creamer {
            n = n + Nutrients(kcal: c.kcal, fat: c.fat, carbs: c.carbs, protein: c.protein, sugar: c.sugar, sodium: c.sodiumMg) * creamerServings
        }
        n = n + Nutrients(kcal: 16, carbs: 4.2, sugar: 4.2) * sugarTsp
        n = n + Nutrients(kcal: 20, carbs: 5, sugar: 5) * Double(syrupPumps)
        return n
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name).font(.headline)
                    HStack(spacing: 18) {
                        StatValue(value: total.kcal.whole, caption: "Cal")
                        StatValue(value: "\(total.protein.whole) g", caption: "Protein")
                        StatValue(value: "\(total.carbs.whole) g", caption: "Carbs")
                        StatValue(value: "\(total.fat.whole) g", caption: "Fat")
                    }
                }
                Section("Coffee") {
                    Picker("Cup", selection: $cupOz) {
                        ForEach([8.0, 10, 12, 16, 20, 24], id: \.self) { Text("\($0.clean) oz").tag($0) }
                    }
                    Toggle("Iced", isOn: $iced)
                    Text("Brewed coffee from grounds or pods has almost no calories. What you add is what counts.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("Milk") {
                    Picker("Milk", selection: $milk) {
                        ForEach(Milk.allCases) { Text($0.label).tag($0) }
                    }
                    if milk != .none {
                        Stepper("\(milkOz.clean) oz (\((milkOz / 8).clean) cup)", value: $milkOz, in: 0...16, step: 0.5)
                    }
                }
                Section("Creamer") {
                    Picker("Creamer", selection: $creamer) {
                        Text("None").tag(FoodItem?.none)
                        ForEach(creamers) { c in Text([c.brand, c.name].filter { !$0.isEmpty }.joined(separator: " ")).tag(Optional(c)) }
                    }
                    if creamer != nil {
                        Stepper("Servings: \(creamerServings.clean) (\(creamer?.baseLabel ?? ""))", value: $creamerServings, in: 0.5...6, step: 0.5)
                    }
                    Button { showScanner = true } label: { Label("Scan a creamer's barcode", systemImage: "barcode.viewfinder") }
                }
                Section("Sweetener") {
                    Stepper("Sugar: \(sugarTsp.clean) tsp", value: $sugarTsp, in: 0...8, step: 0.5)
                    Stepper("Flavored syrup: \(syrupPumps) pump\(syrupPumps == 1 ? "" : "s")", value: $syrupPumps, in: 0...8)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Coffee at home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Log") { log() }.fontWeight(.semibold) }
            }
            .sheet(isPresented: $showScanner) {
                BarcodeLookupView { found in
                    showScanner = false
                    creamer = found.upsert(in: context)
                }
            }
        }
    }

    private func log() {
        let n = total
        var parts = ["\(cupOz.clean) oz\(iced ? " iced" : "")"]
        if milk != .none && milkOz > 0 { parts.append("\(milkOz.clean) oz \(milk.label.lowercased())") }
        if let c = creamer { parts.append("\(creamerServings.clean) × \(c.name.lowercased())") }
        if sugarTsp > 0 { parts.append("\(sugarTsp.clean) tsp sugar") }
        if syrupPumps > 0 { parts.append("\(syrupPumps) pump syrup") }
        let label = parts.joined(separator: ", ")
        let key = "homecoffee-" + (name + label).lowercased().filter { $0.isLetter || $0.isNumber }
        let draft = FoodDraft(key: key, name: name.isEmpty ? "My coffee" : name, source: .custom, baseLabel: label, baseGrams: nil,
                              kcal: n.kcal.rounded(), protein: n.protein.rounded(toPlaces: 1), carbs: n.carbs.rounded(toPlaces: 1),
                              fat: n.fat.rounded(toPlaces: 1), sugar: n.sugar.rounded(toPlaces: 1), sodiumMg: n.sodium.rounded())
        let entry = FoodLog.log(draft, multiplier: 1, amountLabel: label, meal: meal, day: day, in: context)
        entry.drinkKind = DrinkKind.coffee.rawValue
        entry.caffeineMg = (cupOz * 12).rounded()
        Haptics.success()
        onLogged()
        dismiss()
    }
}
