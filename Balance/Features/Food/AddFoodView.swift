import SwiftData
import SwiftUI

/// Search, scan or create a food, then log it to a meal.
struct AddFoodView: View {
    let day: Date
    @State var meal: Meal
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodItem.lastUsed, order: .reverse) private var savedFoods: [FoodItem]

    @State private var query = ""
    @State private var restaurantResults: [FoodDraft] = []
    @State private var basicResults: [FoodDraft] = []
    /// Name matches from the ~400,000 built-in grocery products.
    @State private var brandResults: [FoodDraft] = []
    @State private var coffeeResults: [CoffeeMenu.Hit] = []
    @State private var showCoffee = false
    @State private var showDrinks = false
    @State private var showHomeCoffee = false
    @State private var building: DrinkOrder?
    @State private var estimating = false
    @State private var homemadeText = ""
    @State private var scope: Scope = .recent
    @State private var path: [FoodDraft] = []
    @State private var showScanner = false
    @State private var showLabelScan = false
    @State private var showHomemade = false
    @State private var showQuickAdd = false
    @State private var showCreate = false
    @State private var loggedCount = 0
    @State private var toast: String?
    /// Shown as the Food tab instead of a sheet: no Cancel button, and a note when something is logged.
    var asTab = false
    var profile: UserProfile? = nil
    private let database = FoodDatabase.shared

    enum Scope: String, CaseIterable { case recent = "Recent", frequent = "Frequent", mine = "My Foods" }

    init(day: Date, meal: Meal, asTab: Bool = false, profile: UserProfile? = nil) {
        self.day = day
        self.asTab = asTab
        self.profile = profile
        _meal = State(initialValue: meal)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if query.isEmpty {
                    Section {
                        actions
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                    }
                    Section {
                        Picker("Show", selection: $scope) {
                            ForEach(Scope.allCases, id: \.self) { Text($0.rawValue) }
                        }
                        .pickerStyle(.segmented)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                    }
                    Section {
                        let list = savedList
                        if list.isEmpty {
                            EmptyStateView(symbol: "magnifyingglass", title: emptyTitle,
                                           message: "Search thousands of foods above, scan a barcode, or create your own.")
                                .listRowBackground(Color.clear)
                        }
                        ForEach(list) { item in row(FoodDraft(item), saved: item) }
                    }
                } else {
                    let mine = matchingSaved
                    let personal = mine.filter { $0.source != .barcode }.prefix(8)
                    let grocery = mine.filter { $0.source == .barcode }.prefix(8)
                    if !personal.isEmpty {
                        Section("My foods") { ForEach(Array(personal)) { item in row(FoodDraft(item), saved: item) } }
                    }
                    if !coffeeResults.isEmpty {
                        Section("Coffee shops") { ForEach(coffeeResults) { hit in coffeeRow(hit) } }
                    }
                    if !restaurantResults.isEmpty {
                        Section("Restaurants") { ForEach(restaurantResults.prefix(15)) { food in row(food, saved: nil) } }
                    }
                    if !grocery.isEmpty {
                        Section("Grocery") { ForEach(Array(grocery)) { item in row(FoodDraft(item), saved: item) } }
                    }
                    Section(database.isLoaded ? "Basic foods" : "Loading foods…") {
                        ForEach(basicResults) { food in row(food, saved: nil) }
                    }
                    if !brandResults.isEmpty {
                        Section("Grocery products") { ForEach(brandResults) { food in row(food, saved: nil) } }
                    }
                    Section {
                        describeRow
                    } footer: {
                        if database.isLoaded && basicResults.isEmpty && restaurantResults.isEmpty && brandResults.isEmpty && mine.isEmpty && coffeeResults.isEmpty {
                            Text("No matches in the food lists. Describe it and get an estimate, or create it yourself.")
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
            .task(id: query) {
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled else { return }
                await runSearch()
            }
            .onChange(of: database.isLoaded) { _, _ in
                Task { await runSearch() }
            }
            .navigationTitle(asTab ? "Food" : "Add to \(meal.label)")
            .navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) {
                if let toast {
                    Label(toast, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .background(Color.brand, in: Capsule())
                        .padding(.bottom, 24)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onChange(of: loggedCount) { _, _ in
                guard asTab else { return }
                withAnimation(.snappy) { toast = "Logged to \(meal.label)" }
                Task { try? await Task.sleep(for: .seconds(2)); withAnimation(.snappy) { toast = nil } }
            }
            .toolbar {
                if asTab {
                    if let profile {
                        ToolbarItem(placement: .topBarTrailing) { AskCoachButton(profile: profile) }
                    }
                } else {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(loggedCount > 0 ? "Done" : "Cancel") { dismiss() }
                            .fontWeight(loggedCount > 0 ? .semibold : .regular)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Menu {
                        Picker("Meal", selection: $meal) {
                            ForEach(Meal.allCases) { Label($0.label, systemImage: $0.symbol).tag($0) }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(meal.label).font(.headline)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationDestination(for: FoodDraft.self) { food in
                FoodDetailView(food: food, meal: meal, day: day, onReplace: { new in
                    if let i = path.lastIndex(where: { $0.key == food.key }) { path[i] = new }
                }) { loggedCount += 1 }
            }
            .sheet(isPresented: $showLabelScan) {
                LabelScanView { draft in
                    showLabelScan = false
                    path.append(draft)
                }
            }
            .fullScreenCover(isPresented: $showHomemade) {
                HomemadeMealView(meal: meal, day: day, initialDescription: homemadeText) { loggedCount += 1 }
            }
            .sheet(isPresented: $showScanner) {
                BarcodeLookupView { found in
                    showScanner = false
                    path.append(found)
                }
            }
            .sheet(isPresented: $showQuickAdd) {
                QuickAddView(meal: meal, day: day) { loggedCount += 1 }
                    .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showDrinks) {
                DrinksHubView(meal: meal, day: day) { loggedCount += 1 }
            }
            .sheet(isPresented: $showCoffee) {
                CoffeeShopsView(meal: meal, day: day) { loggedCount += 1 }
            }
            .sheet(isPresented: $showHomeCoffee) {
                HomeCoffeeView(meal: meal, day: day) { loggedCount += 1 }
            }
            .sheet(item: $building) { order in
                DrinkBuilderView(order: order, meal: meal, day: day) { loggedCount += 1 }
            }
            .sheet(isPresented: $showCreate) {
                CreateFoodView(initialName: query) { draft in
                    showCreate = false
                    path.append(draft)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if loggedCount > 0 {
                Label("\(loggedCount) added to \(meal.label)", systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.bottom, 12)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: loggedCount)
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                actionTile("Barcode", symbol: "barcode.viewfinder") { showScanner = true }
                actionTile("Label", symbol: "doc.text.viewfinder") { showLabelScan = true }
                actionTile("Homemade", symbol: "frying.pan") { homemadeText = ""; showHomemade = true }
            }
            HStack(spacing: 10) {
                actionTile("Drinks", symbol: "cup.and.saucer") { showDrinks = true }
                actionTile("Quick add", symbol: "bolt") { showQuickAdd = true }
                actionTile("Create", symbol: "square.and.pencil") { showCreate = true }
            }
            if let profile {
                NavigationLink { MealPlanView(profile: profile) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "calendar").font(.title3.weight(.semibold)).foregroundStyle(Color.brand)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Meal plan").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                            Text("Week · Recipes · Prep · Groceries").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(14)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: Metrics.smallCorner, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func actionTile(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Color.brand)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.primary)
            }
            .frame(maxWidth: .infinity, minHeight: 76)
            .background(Color.card, in: RoundedRectangle(cornerRadius: Metrics.smallCorner, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var savedList: [FoodItem] {
        switch scope {
        case .recent: return Array(savedFoods.filter { $0.useCount > 0 }.prefix(40))
        case .frequent: return Array(savedFoods.filter { $0.useCount > 1 }.sorted { $0.useCount > $1.useCount }.prefix(40))
        case .mine: return savedFoods.filter { $0.source == .custom || $0.isFavorite }.sorted { $0.name < $1.name }
        }
    }

    private var emptyTitle: String {
        switch scope {
        case .recent: return "Nothing logged yet"
        case .frequent: return "No favorites yet"
        case .mine: return "No custom foods"
        }
    }

    /// Her saved foods that match, best first.
    private var matchingSaved: [FoodItem] {
        let q = FoodSearch.parse(query)
        return savedFoods
            .compactMap { item -> (Double, FoodItem)? in
                FoodSearch.score(item.name + " " + item.brand, query: q).map { ($0 + Double(min(item.useCount, 10)), item) }
            }
            .sorted { $0.0 > $1.0 }
            .map(\.1)
    }

    private func runSearch() async {
        let q = query
        guard !q.trimmingCharacters(in: .whitespaces).isEmpty else {
            restaurantResults = []; basicResults = []; coffeeResults = []; brandResults = []
            return
        }
        let found = await Task.detached { FoodDatabase.shared.searchGrouped(q) }.value
        let coffee = await Task.detached { CoffeeMenu.search(q) }.value
        let brands = await Task.detached { BarcodeDatabase.shared.search(q) }.value
        let menus = await Task.detached { BarcodeDatabase.shared.searchMenus(q) }.value
        guard q == query else { return }
        brandResults = brands
        restaurantResults = menus + found.restaurants
        basicResults = found.basics
        coffeeResults = coffee
    }

    private var describeRow: some View {
        Button {
            Task { await describe() }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").font(.title3).foregroundStyle(Color.brand).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Describe it: \u{201C}\(query)\u{201D}").font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
                    Text(FoodEstimateAI.isAvailable ? "Get an estimate from Apple Intelligence. You can adjust it before logging."
                         : "Build it from ingredients. Apple Intelligence isn't on, so amounts are worked out from the food lists.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if estimating { ProgressView() }
            }
        }
        .disabled(estimating)
        .listRowBackground(Color.card)
    }

    private func describe() async {
        let text = query
        if FoodEstimateAI.isAvailable {
            estimating = true
            defer { estimating = false }
            if let draft = await FoodEstimateAI.estimate(text) {
                path.append(draft)
                return
            }
        }
        homemadeText = text
        showHomemade = true
    }

    private func coffeeRow(_ hit: CoffeeMenu.Hit) -> some View {
        HStack(spacing: 12) {
            Button {
                switch hit.kind {
                case .drink(let order): building = order
                case .food(let draft): path.append(draft)
                }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(hit.title).font(.subheadline).foregroundStyle(.primary).lineLimit(2)
                        Text(NoNumbers.isOn ? hit.subtitle : "\(hit.subtitle) · \(hit.kcal.whole) cal").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .listRowBackground(Color.card)
    }

    private func row(_ food: FoodDraft, saved: FoodItem?) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: food) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(food.name).font(.subheadline).lineLimit(2)
                    Text([food.brand, NoNumbers.isOn ? food.baseLabel : "\(food.kcal.whole) cal · \(food.baseLabel)"].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Button {
                FoodLog.log(food, multiplier: 1, amountLabel: food.baseLabel, meal: meal, day: day, in: context)
                Haptics.success()
                loggedCount += 1
            } label: {
                Image(systemName: "plus")
                    .font(.footnote.weight(.bold))
                    .frame(width: 30, height: 30)
                    .background(Color.brand.opacity(0.12), in: Circle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Quick log \(food.name)")
        }
        .listRowBackground(Color.card)
        .swipeActions {
            if let saved, saved.source == .custom {
                Button("Delete", role: .destructive) { context.delete(saved) }
            }
            if let saved {
                Button(saved.isFavorite ? "Unstar" : "Star") { saved.isFavorite.toggle() }.tint(.orange)
            }
        }
    }
}
