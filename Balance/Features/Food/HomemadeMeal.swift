import PhotosUI
import SwiftData
import SwiftUI
import Vision
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Ingredients

/// One ingredient in a home-cooked dish, matched to a food in the USDA database.
struct RecipeIngredient: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var amount: Double
    var unit: String
    var searchTerm: String
    var estimated: Bool
    var match: FoodDraft?

    /// Grams used, from the amount and unit (using the food's own cup/slice sizes when known).
    var grams: Double {
        let u = unit.lowercased()
        switch u {
        case "g", "gram", "grams": return amount
        case "kg": return amount * 1000
        case "oz", "ounce", "ounces": return amount * 28.35
        case "lb", "lbs", "pound", "pounds": return amount * 453.6
        case "ml": return amount
        default: break
        }
        if let grams = portionGrams(for: u) { return amount * grams }
        switch u {
        case "cup", "cups": return amount * 150
        case "tbsp", "tablespoon", "tablespoons": return amount * 15
        case "tsp", "teaspoon", "teaspoons": return amount * 5
        case "slice", "slices": return amount * 30
        case "handful": return amount * 30
        case "pinch": return amount * 0.5
        case "can": return amount * 400
        default: return amount * 100
        }
    }

    private func portionGrams(for unit: String) -> Double? {
        guard let portions = match?.portions, !portions.isEmpty else { return nil }
        let keys: [String]
        switch unit {
        case "cup", "cups": keys = ["cup"]
        case "tbsp", "tablespoon", "tablespoons": keys = ["tbsp", "tablespoon"]
        case "tsp", "teaspoon", "teaspoons": keys = ["tsp", "teaspoon"]
        case "slice", "slices": keys = ["slice"]
        case "", "whole", "piece", "pieces", "each", "medium", "large", "small":
            keys = unit.isEmpty || ["whole", "piece", "pieces", "each"].contains(unit) ? ["medium", "whole", "large", "each", "piece"] : [unit]
        default: keys = [unit]
        }
        for key in keys {
            if let p = portions.first(where: { $0.label.lowercased().contains(key) }) {
                // Labels look like "1 cup, chopped" or "0.5 cup"; divide by the leading amount.
                let lead = Double(p.label.split(separator: " ").first.map(String.init) ?? "") ?? 1
                return p.grams / max(lead, 0.01)
            }
        }
        return nil
    }

    var multiplier: Double { (match?.baseGrams).map { grams / $0 } ?? 0 }
    var kcal: Double { (match?.kcal ?? 0) * multiplier }
    var protein: Double { (match?.protein ?? 0) * multiplier }
    var carbs: Double { (match?.carbs ?? 0) * multiplier }
    var fat: Double { (match?.fat ?? 0) * multiplier }
    var fiber: Double { (match?.fiber ?? 0) * multiplier }
    var sugar: Double { (match?.sugar ?? 0) * multiplier }
    var sodium: Double { (match?.sodiumMg ?? 0) * multiplier }

    var amountText: String { "\(amount.clean) \(unit)".trimmingCharacters(in: .whitespaces) }
}

enum RecipeParser {
    static let units = ["g", "grams", "gram", "kg", "oz", "ounce", "ounces", "lb", "lbs", "pound", "pounds", "cup", "cups",
                        "tbsp", "tablespoon", "tablespoons", "tsp", "teaspoon", "teaspoons", "slice", "slices", "can",
                        "handful", "pinch", "ml", "piece", "pieces", "whole", "medium", "large", "small"]
    private static let descriptors: Set<String> = ["chopped", "diced", "sliced", "shredded", "grated", "minced", "fresh",
                                                   "some", "a", "an", "of", "the", "bits", "pieces", "little", "bit"]

    /// Rule-based reading of "1 lb ground beef, 3 potatoes chopped, 1 cup cheese".
    static func parse(_ text: String) -> [RecipeIngredient] {
        let parts = text.lowercased()
            .replacingOccurrences(of: " and ", with: ",")
            .replacingOccurrences(of: " with ", with: ",")
            .split(whereSeparator: { ",;\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return parts.map { part in
            var words = part.split(separator: " ").map(String.init)
            var amount: Double?
            var unit = ""
            if let first = words.first, let n = number(first) {
                amount = n
                words.removeFirst()
            }
            if let first = words.first, units.contains(first) {
                unit = first
                words.removeFirst()
                if words.first == "of" { words.removeFirst() }
            }
            let name = words.joined(separator: " ")
            let term = words.filter { !descriptors.contains($0) }.joined(separator: " ")
            let estimated = amount == nil
            if amount == nil {
                let guess = typical(for: name)
                amount = guess.0
                unit = guess.1
            }
            return RecipeIngredient(name: name.isEmpty ? part : name, amount: amount ?? 1, unit: unit,
                                    searchTerm: term.isEmpty ? name : term, estimated: estimated)
        }
    }

    static func number(_ s: String) -> Double? {
        if let d = Double(s) { return d }
        if s.contains("/") {
            let p = s.split(separator: "/").compactMap { Double($0) }
            if p.count == 2, p[1] != 0 { return p[0] / p[1] }
        }
        let words = ["one": 1.0, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "half": 0.5, "a": 1, "an": 1]
        return words[s]
    }

    /// Reasonable amounts when she doesn't give one. Marked as estimates so she can adjust.
    static func typical(for name: String) -> (Double, String) {
        let table: [(String, Double, String)] = [
            ("ground", 1, "lb"), ("beef", 1, "lb"), ("chicken", 1, "lb"), ("turkey", 1, "lb"), ("pork", 1, "lb"),
            ("potato", 3, "medium"), ("rice", 2, "cup"), ("pasta", 8, "oz"), ("cheese", 1, "cup"),
            ("bacon", 0.25, "cup"), ("onion", 1, "medium"), ("egg", 4, "whole"), ("oil", 1, "tbsp"), ("butter", 1, "tbsp"),
            ("bean", 1, "can"), ("tomato", 1, "can"), ("sauce", 1, "cup"), ("milk", 1, "cup"), ("cream", 0.5, "cup"),
        ]
        for (key, amount, unit) in table where name.contains(key) { return (amount, unit) }
        return (100, "g")
    }

    /// Finds the closest USDA food, loosening the search if needed.
    static func match(_ term: String) -> FoodDraft? {
        let db = FoodDatabase.shared
        var words = term.lowercased().split(separator: " ").map(String.init).filter { !descriptors.contains($0) }
        while !words.isEmpty {
            let q = words.joined(separator: " ")
            if let hit = db.search(q, limit: 1).first { return hit }
            let singular = words.map { $0.hasSuffix("es") && $0.count > 4 ? String($0.dropLast(2)) : $0.hasSuffix("s") ? String($0.dropLast()) : $0 }
            if singular != words, let hit = db.search(singular.joined(separator: " "), limit: 1).first { return hit }
            words.removeFirst()
        }
        return nil
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct AIMeal {
    @Guide(description: "Every ingredient in the dish as described")
    var ingredients: [AIIngredient]
    @Guide(description: "How many servings the whole dish makes if the person said so, otherwise 0")
    var servings: Int
}

@available(iOS 26.0, *)
@Generable
struct AIIngredient {
    @Guide(description: "Ingredient in plain words, for example 'ground beef 80% lean'")
    var name: String
    @Guide(description: "Amount used for the whole dish. If not given, estimate a typical home-cooking amount")
    var amount: Double
    @Guide(description: "One of: g, oz, lb, cup, tbsp, tsp, slice, whole")
    var unit: String
    @Guide(description: "Two or three words to search the USDA food database, for example 'beef ground raw', 'potatoes raw', 'cheddar cheese', 'bacon cooked'")
    var searchTerm: String
    @Guide(description: "True if the amount was not stated and you estimated it")
    var estimated: Bool
}
#endif

enum RecipeAI {
    /// Uses the on-device model to turn a description into ingredients with amounts. Nil if unavailable.
    static func parse(_ description: String, photoHints: [String]) async -> (ingredients: [RecipeIngredient], servings: Int)? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), CoachChat.currentStatus() == .available {
            let session = LanguageModelSession(instructions: """
            You turn a home-cooked meal description into a list of ingredients with amounts for the whole dish. \
            Use the amounts the person gives. When an amount isn't given, estimate a typical home-cooking amount and mark it estimated. \
            Don't add ingredients the person didn't mention, except cooking oil if they say something was fried.
            """)
            var prompt = "Meal: \(description)"
            if !photoHints.isEmpty { prompt += "\nThe photo looks like it contains: \(photoHints.joined(separator: ", "))." }
            do {
                let result = try await session.respond(to: prompt, generating: AIMeal.self).content
                let items = result.ingredients.map {
                    RecipeIngredient(name: $0.name, amount: max(0, $0.amount), unit: $0.unit.lowercased(),
                                     searchTerm: $0.searchTerm, estimated: $0.estimated)
                }
                return items.isEmpty ? nil : (items, result.servings)
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}

enum MealPhoto {
    /// Food-related things Apple's on-device image classifier sees in the photo.
    static func hints(_ image: UIImage) async -> [String] {
        guard let cg = image.scaled(maxSide: 1024).cgImage else { return [] }
        let orientation = image.cgOrientation
        let ignore: Set<String> = ["food", "dish", "meal", "foodware", "tableware", "plate", "bowl", "structure", "table", "utensil", "people", "adult"]
        return await withCheckedContinuation { cont in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNClassifyImageRequest()
                try? VNImageRequestHandler(cgImage: cg, orientation: orientation).perform([request])
                let labels = (request.results ?? [])
                    .filter { $0.confidence > 0.3 && !ignore.contains($0.identifier) }
                    .prefix(6)
                    .map { $0.identifier.replacingOccurrences(of: "_", with: " ") }
                cont.resume(returning: Array(labels))
            }
        }
    }
}

// MARK: - Screen

/// Log a home-cooked meal: describe it (and optionally snap a photo), check the ingredients, log your portion.
struct HomemadeMealView: View {
    let meal: Meal
    let day: Date
    var onLogged: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var title = ""
    @State private var description = ""
    @State private var photo: UIImage?
    @State private var photoItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var hints: [String] = []
    @State private var ingredients: [RecipeIngredient] = []
    @State private var servingsMade: Double = 4
    @State private var servingsEaten: Double = 1
    @State private var working = false
    @State private var usedAI = false
    @State private var editing: RecipeIngredient?
    @State private var saveRecipe = true
    @State private var logMeal: Meal

    init(meal: Meal, day: Date, onLogged: @escaping () -> Void = {}) {
        self.meal = meal
        self.day = day
        self.onLogged = onLogged
        _logMeal = State(initialValue: meal)
    }

    private func total(_ f: (RecipeIngredient) -> Double) -> Double { ingredients.reduce(0) { $0 + f($1) } }
    private var perServing: Double { max(servingsMade, 0.25) }
    private var eatenFactor: Double { servingsEaten / perServing }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    describeCard
                    if !ingredients.isEmpty {
                        ingredientsCard
                        portionCard
                        resultCard
                    }
                }
                .padding(Metrics.gutter)
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground()
            .navigationTitle("Homemade meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { img in setPhoto(img) }.ignoresSafeArea()
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) { setPhoto(img) }
                }
            }
            .sheet(item: $editing) { ing in
                NavigationStack {
                    IngredientEditor(ingredient: ing) { updated in
                        if let i = ingredients.firstIndex(where: { $0.id == updated.id }) { ingredients[i] = updated }
                    } onDelete: {
                        ingredients.removeAll { $0.id == ing.id }
                    }
                }
                .presentationDetents([.large])
            }
            .onAppear { FoodDatabase.shared.loadIfNeeded() }
        }
    }

    private var describeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Group {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill()
                    } else {
                        Image(systemName: "camera").font(.title2).foregroundStyle(Color.accentColor)
                            .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.accentColor.opacity(0.1))
                    }
                }
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 8) {
                    TextField("Name it, e.g. Loaded potato skillet", text: $title).font(.headline)
                    HStack(spacing: 8) {
                        Button("Take photo") { showCamera = true }.buttonStyle(.soft)
                        PhotosPicker(selection: $photoItem, matching: .images) { Image(systemName: "photo") }.buttonStyle(.soft)
                    }
                }
            }
            if !hints.isEmpty {
                Text("The photo looks like it has:").font(.caption).foregroundStyle(.secondary)
                FlowLayout(spacing: 6) {
                    ForEach(hints, id: \.self) { h in
                        Button { description += (description.isEmpty ? "" : ", ") + h } label: {
                            Label(h, systemImage: "plus").font(.caption.weight(.medium))
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(Color.cardRaised, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Text("What's in it?").font(.subheadline.weight(.semibold))
            TextField("1 lb ground beef, 3 potatoes chopped, 1 cup shredded cheddar, 1/4 cup bacon bits",
                      text: $description, axis: .vertical)
                .lineLimit(3...6)
                .padding(10)
                .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("Amounts for the whole dish work best. Tap the mic on the keyboard to say it instead. Missing amounts get a typical estimate you can fix.")
                .font(.caption).foregroundStyle(.secondary)
            Button {
                Task { await calculate() }
            } label: {
                HStack {
                    if working { ProgressView().tint(.white) }
                    Text(ingredients.isEmpty ? "Calculate nutrition" : "Recalculate")
                }
            }
            .buttonStyle(.primary)
            .disabled(description.trimmingCharacters(in: .whitespaces).isEmpty || working)
        }
        .card()
    }

    private var ingredientsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Ingredients").font(.headline)
                Spacer()
                Text(usedAI ? "Read by on-device AI" : "Read from your list").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(ingredients) { ing in
                Button { editing = ing } label: {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(ing.amountText) \(ing.name)").font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                            Text(ing.match?.name ?? "No match found. Tap to choose a food.")
                                .font(.caption).foregroundStyle(ing.match == nil ? Color.orange : Color.secondary).lineLimit(2)
                            if ing.estimated {
                                Text("Amount estimated. Tap to adjust.").font(.caption2).foregroundStyle(.orange)
                            }
                        }
                        Spacer()
                        Text("\(ing.kcal.whole)").font(.number(15, weight: .medium)).foregroundStyle(.primary)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
                Divider()
            }
            Button {
                let new = RecipeIngredient(name: "", amount: 100, unit: "g", searchTerm: "", estimated: false)
                ingredients.append(new)
                editing = new
            } label: { Label("Add ingredient", systemImage: "plus") }
            .font(.subheadline.weight(.semibold))
        }
        .card()
    }

    private var portionCard: some View {
        VStack(spacing: 0) {
            HStack {
                Text("The whole dish made")
                Spacer()
                stepper($servingsMade, step: 1, min: 1)
                Text("servings").foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
            Divider()
            HStack {
                Text("I ate")
                Spacer()
                stepper($servingsEaten, step: 0.25, min: 0.25)
                Text(servingsEaten == 1 ? "serving" : "servings").foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
            Divider()
            Picker("Meal", selection: $logMeal) {
                ForEach(Meal.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.top, 10)
        }
        .card(padding: 14)
    }

    private func stepper(_ value: Binding<Double>, step: Double, min: Double) -> some View {
        HStack(spacing: 6) {
            Button { value.wrappedValue = Swift.max(min, value.wrappedValue - step) } label: {
                Image(systemName: "minus").frame(width: 28, height: 28)
            }
            .buttonStyle(.bordered).buttonBorderShape(.circle)
            Text(value.wrappedValue.clean).font(.number(17)).frame(minWidth: 34)
            Button { value.wrappedValue += step } label: { Image(systemName: "plus").frame(width: 28, height: 28) }
                .buttonStyle(.bordered).buttonBorderShape(.circle)
        }
    }

    private var resultCard: some View {
        let kcal = total(\.kcal) * eatenFactor
        let p = total(\.protein) * eatenFactor
        let c = total(\.carbs) * eatenFactor
        let f = total(\.fat) * eatenFactor
        return VStack(alignment: .leading, spacing: 12) {
            Text("Your portion").font(.headline)
            HStack(spacing: 20) {
                StatValue(value: kcal.whole, caption: "Calories")
                StatValue(value: "\(p.whole)g", caption: "Protein")
                StatValue(value: "\(c.whole)g", caption: "Carbs")
                StatValue(value: "\(f.whole)g", caption: "Fat")
            }
            Text("Whole dish: \(total(\.kcal).whole) cal · \((total(\.grams) / 453.6).clean) lb of ingredients. Nutrition comes from USDA data for each ingredient, so check the amounts above for the best accuracy.")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Save as a recipe to log again", isOn: $saveRecipe).font(.subheadline)
            Button("Log to \(logMeal.label)") { log() }
                .buttonStyle(.primary)
                .disabled(ingredients.allSatisfy { $0.match == nil })
        }
        .card()
    }

    // MARK: Actions

    private func setPhoto(_ img: UIImage) {
        photo = img
        Task { hints = await MealPhoto.hints(img) }
    }

    private func calculate() async {
        working = true
        defer { working = false }
        FoodDatabase.shared.loadIfNeeded()
        var parsed: [RecipeIngredient]
        if let ai = await RecipeAI.parse(description, photoHints: hints) {
            parsed = ai.ingredients
            usedAI = true
            if ai.servings > 0 { servingsMade = Double(ai.servings) }
        } else {
            parsed = RecipeParser.parse(description)
            usedAI = false
        }
        // Wait briefly for the food database if it's still loading.
        for _ in 0..<20 where !FoodDatabase.shared.isLoaded { try? await Task.sleep(for: .milliseconds(150)) }
        for i in parsed.indices {
            parsed[i].match = RecipeParser.match(parsed[i].searchTerm) ?? RecipeParser.match(parsed[i].name)
        }
        ingredients = parsed
        if title.isEmpty { title = "Homemade meal" }
        Haptics.success()
    }

    private func log() {
        let servings = perServing
        let name = title.trimmingCharacters(in: .whitespaces).isEmpty ? "Homemade meal" : title
        let draft = FoodDraft(key: "recipe-\(UUID().uuidString)", name: name, brand: "Homemade",
                              source: saveRecipe ? .custom : .quick, baseLabel: "1 serving", baseGrams: total(\.grams) / servings,
                              kcal: total(\.kcal) / servings, protein: total(\.protein) / servings, carbs: total(\.carbs) / servings,
                              fat: total(\.fat) / servings, fiber: total(\.fiber) / servings, sugar: total(\.sugar) / servings,
                              sodiumMg: total(\.sodium) / servings)
        let label = servingsEaten == 1 ? "1 serving" : "\(servingsEaten.clean) servings"
        FoodLog.log(draft, multiplier: servingsEaten, amountLabel: label, meal: logMeal, day: day, in: context)
        Haptics.success()
        onLogged()
        dismiss()
    }
}

/// Change an ingredient's amount, unit or the food it's matched to.
struct IngredientEditor: View {
    @State var ingredient: RecipeIngredient
    var onSave: (RecipeIngredient) -> Void
    var onDelete: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [FoodDraft] = []

    init(ingredient: RecipeIngredient, onSave: @escaping (RecipeIngredient) -> Void, onDelete: @escaping () -> Void) {
        _ingredient = State(initialValue: ingredient)
        self.onSave = onSave
        self.onDelete = onDelete
        _query = State(initialValue: ingredient.searchTerm.isEmpty ? ingredient.name : ingredient.searchTerm)
    }

    private let unitChoices = ["g", "oz", "lb", "cup", "tbsp", "tsp", "slice", "whole"]

    var body: some View {
        List {
            Section {
                TextField("Ingredient", text: $ingredient.name)
                HStack {
                    Text("Amount")
                    Spacer()
                    DecimalField(placeholder: "0", value: $ingredient.amount).frame(maxWidth: 90)
                    Picker("Unit", selection: $ingredient.unit) {
                        ForEach(Array(Set(unitChoices + [ingredient.unit])).sorted(), id: \.self) { Text($0.isEmpty ? "whole" : $0).tag($0) }
                    }
                    .labelsHidden()
                }
                LabeledContent("Weight", value: "\(ingredient.grams.whole) g")
                LabeledContent("Calories", value: ingredient.kcal.whole)
            } footer: {
                if ingredient.estimated { Text("This amount was estimated. Change it to match what you used.") }
            }
            .listRowBackground(Color.card)

            Section("Matched food") {
                TextField("Search foods", text: $query)
                    .onSubmit { results = FoodDatabase.shared.search(query, limit: 25) }
                if let m = ingredient.match {
                    Label(m.name, systemImage: "checkmark.circle.fill").foregroundStyle(Color.positive).font(.subheadline)
                }
                ForEach(results) { food in
                    Button {
                        ingredient.match = food
                        ingredient.searchTerm = query
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(food.name).font(.subheadline).foregroundStyle(.primary)
                            Text("\(food.kcal.whole) cal per 100 g").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .listRowBackground(Color.card)

            Section {
                Button("Remove ingredient", role: .destructive) { onDelete(); dismiss() }
            }
            .listRowBackground(Color.card)
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(ingredient.name.isEmpty ? "Ingredient" : ingredient.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    ingredient.estimated = false
                    onSave(ingredient)
                    dismiss()
                }
                .fontWeight(.semibold)
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            results = FoodDatabase.shared.search(query, limit: 25)
        }
    }
}
