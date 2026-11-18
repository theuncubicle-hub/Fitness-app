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
    @State private var results: [FoodDraft] = []
    @State private var scope: Scope = .recent
    @State private var path: [FoodDraft] = []
    @State private var showScanner = false
    @State private var showLabelScan = false
    @State private var showHomemade = false
    @State private var showQuickAdd = false
    @State private var showCreate = false
    @State private var loggedCount = 0
    private let database = FoodDatabase.shared

    enum Scope: String, CaseIterable { case recent = "Recent", frequent = "Frequent", mine = "My Foods" }

    init(day: Date, meal: Meal) {
        self.day = day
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
                    let mine = savedFoods.filter { matches($0.name + " " + $0.brand) }.prefix(8)
                    if !mine.isEmpty {
                        Section("Your foods") { ForEach(Array(mine)) { item in row(FoodDraft(item), saved: item) } }
                    }
                    Section(database.isLoaded ? "All foods" : "Loading foods…") {
                        ForEach(results) { food in row(food, saved: nil) }
                        if database.isLoaded && results.isEmpty && mine.isEmpty {
                            EmptyStateView(symbol: "questionmark.circle", title: "No matches",
                                           message: "Try fewer words, or create this food yourself.")
                                .listRowBackground(Color.clear)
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
                let q = query
                results = await Task.detached { FoodDatabase.shared.search(q) }.value
            }
            .onChange(of: database.isLoaded) { _, _ in
                let q = query
                if !q.isEmpty { results = database.search(q) }
            }
            .navigationTitle("Add to \(meal.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(loggedCount > 0 ? "Done" : "Cancel") { dismiss() }
                        .fontWeight(loggedCount > 0 ? .semibold : .regular)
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
                HomemadeMealView(meal: meal, day: day) { loggedCount += 1 }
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
                actionTile("Homemade", symbol: "frying.pan") { showHomemade = true }
            }
            HStack(spacing: 10) {
                actionTile("Quick add", symbol: "bolt") { showQuickAdd = true }
                actionTile("Create", symbol: "square.and.pencil") { showCreate = true }
            }
        }
    }

    private func actionTile(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.title3.weight(.semibold)).foregroundStyle(Color.accentColor)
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

    private func matches(_ text: String) -> Bool {
        let hay = text.lowercased()
        return query.lowercased().split(separator: " ").allSatisfy { hay.contains($0) }
    }

    private func row(_ food: FoodDraft, saved: FoodItem?) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: food) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(food.name).font(.subheadline).lineLimit(2)
                    Text([food.brand, "\(food.kcal.whole) cal · \(food.baseLabel)"].filter { !$0.isEmpty }.joined(separator: " · "))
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
                    .background(Color.accentColor.opacity(0.12), in: Circle())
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
