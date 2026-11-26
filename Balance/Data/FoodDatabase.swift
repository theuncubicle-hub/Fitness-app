import Foundation
import Observation

/// The offline USDA food list bundled with the app. Searched entirely on the phone.
@Observable
final class FoodDatabase {
    static let shared = FoodDatabase()

    struct Food {
        let id: Int
        let name: String
        let group: String
        let search: String
        let kcal, protein, carbs, fat, fiber, sugar, sodium: Double
        let portions: [Portion]
        let commas: Int
        let words: [String]
        var isRestaurant: Bool { group == "Restaurant Foods" || group == "Fast Foods" }
    }

    private(set) var isLoaded = false
    @ObservationIgnored private var foods: [Food] = []

    private init() {}

    func loadIfNeeded() {
        guard !isLoaded else { return }
        Task.detached(priority: .utility) {
            let loaded = Self.load()
            await MainActor.run {
                self.foods = loaded
                self.isLoaded = true
            }
        }
    }

    private static func load() -> [Food] {
        guard let url = Bundle.main.url(forResource: "foods", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let rows = try? JSONSerialization.jsonObject(with: data) as? [[Any]] else { return [] }
        func num(_ v: Any) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
        return rows.compactMap { row in
            guard row.count >= 11, let name = row[1] as? String else { return nil }
            let portions = (row[10] as? [[Any]] ?? []).compactMap { p -> Portion? in
                guard p.count == 2, let label = p[0] as? String else { return nil }
                return Portion(label: label, grams: num(p[1]))
            }
            return Food(id: (row[0] as? NSNumber)?.intValue ?? 0, name: name, group: row[2] as? String ?? "",
                        search: name.lowercased().folding(options: .diacriticInsensitive, locale: nil),
                        kcal: num(row[3]), protein: num(row[4]), carbs: num(row[5]), fat: num(row[6]),
                        fiber: num(row[7]), sugar: num(row[8]), sodium: num(row[9]), portions: portions,
                        commas: name.filter { $0 == "," }.count, words: FoodSearch.tokens(name))
        }
    }

    /// Best matches for a search. Word order, plurals and small typos don't matter.
    func search(_ query: String, limit: Int = 60) -> [FoodDraft] {
        scored(query, limit: limit).map { Self.draft($0) }
    }

    /// Matches split into restaurant/fast-food items and everyday foods.
    func searchGrouped(_ query: String, limit: Int = 60) -> (restaurants: [FoodDraft], basics: [FoodDraft]) {
        let hits = scored(query, limit: limit)
        return (hits.filter(\.isRestaurant).map { Self.draft($0) }, hits.filter { !$0.isRestaurant }.map { Self.draft($0) })
    }

    private func scored(_ query: String, limit: Int) -> [Food] {
        let q = FoodSearch.parse(query)
        guard !q.required.isEmpty || !q.cooking.isEmpty else { return [] }
        let phrase = q.required.joined(separator: " ")
        var out: [(Double, Food)] = []
        for food in foods {
            guard var score = FoodSearch.score(food.name, words: food.words, query: q) else { continue }
            if let first = q.required.first, food.words.first == first { score += 30 }
            if !phrase.isEmpty && food.search.hasPrefix(phrase) { score += 15 }
            if food.search.contains("raw") && q.cooking.isEmpty { score += 3 }
            score -= Double(food.commas) * 4
            score -= Double(food.words.count) * 1.2
            out.append((score, food))
        }
        return out.sorted { $0.0 > $1.0 }.prefix(limit).map(\.1)
    }

    static func draft(_ f: Food) -> FoodDraft {
        FoodDraft(key: "usda-\(f.id)", name: f.name, brand: f.isRestaurant ? "Restaurant" : "", source: .usda, baseLabel: "100 g", baseGrams: 100,
                  kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat,
                  fiber: f.fiber, sugar: f.sugar, sodiumMg: f.sodium, portions: f.portions)
    }
}

/// Search helpers shared by the food list, saved foods and coffee menus.
enum FoodSearch {
    static let stopWords: Set<String> = ["a", "an", "the", "of", "and", "with", "w", "in", "on", "my", "some"]

    /// Cooking words that shouldn't block a match. "air fried chicken" still finds roasted or baked chicken.
    static let cookingWords: [String: [String]] = [
        "fried": ["fried", "roasted", "baked", "cooked"], "air": [], "airfried": ["roasted", "baked", "cooked"],
        "grilled": ["grilled", "broiled", "roasted", "cooked"], "baked": ["baked", "roasted", "cooked"],
        "roasted": ["roasted", "baked", "cooked"], "sauteed": ["cooked", "fried", "sauteed"], "steamed": ["boiled", "steamed", "cooked"],
        "boiled": ["boiled", "cooked"], "broiled": ["broiled", "roasted", "cooked"], "smoked": ["smoked", "cooked"],
        "homemade": [], "fresh": [], "cooked": ["cooked"], "pan": [], "seared": ["cooked", "roasted"],
    ]

    static func normalize(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil).replacingOccurrences(of: "'", with: "")
    }

    /// Lower-case words with plurals folded to singular.
    static func tokens(_ text: String) -> [String] {
        normalize(text)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map { singular(String($0)) }
            .filter { !$0.isEmpty && !stopWords.contains($0) }
    }

    static func singular(_ w: String) -> String {
        guard w.count > 3 else { return w }
        if w.hasSuffix("ies") { return String(w.dropLast(3)) + "y" }
        if w.hasSuffix("oes") || w.hasSuffix("ches") || w.hasSuffix("shes") || w.hasSuffix("sses") || w.hasSuffix("xes") { return String(w.dropLast(2)) }
        if w.hasSuffix("ss") || w.hasSuffix("us") || w.hasSuffix("is") { return w }
        if w.hasSuffix("s") { return String(w.dropLast()) }
        return w
    }

    /// A typed word matches a word in a name if it's the start of it, or one typo away for longer words.
    static func matches(_ typed: String, _ word: String) -> Bool {
        if word.hasPrefix(typed) { return true }
        if typed.count >= 5 && word.count >= 4 && abs(typed.count - word.count) <= 1 { return editDistance(typed, word, max: 1) <= 1 }
        return false
    }

    static func editDistance(_ a: String, _ b: String, max limit: Int) -> Int {
        let a = Array(a), b = Array(b)
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var cur = [Int](repeating: 0, count: b.count + 1)
            cur[0] = i
            var rowMin = i
            for j in 1...b.count {
                cur[j] = Swift.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                rowMin = Swift.min(rowMin, cur[j])
            }
            if rowMin > limit { return rowMin }
            prev = cur
        }
        return prev[b.count]
    }

    /// Splits a query into words that must match and cooking words that only help ranking.
    static func parse(_ query: String) -> (required: [String], cooking: [String]) {
        var words = tokens(query)
        // "air fried" / "air-fried" is one idea.
        if let i = words.firstIndex(of: "air"), i + 1 < words.count, words[i + 1].hasPrefix("fr") {
            words.remove(at: i + 1); words[i] = "airfried"
        }
        var required: [String] = [], cooking: [String] = []
        for w in words {
            if let alts = cookingWords[w] { cooking.append(contentsOf: alts) } else { required.append(w) }
        }
        return (required, cooking)
    }

    /// Does this text match the query? Returns a score, or nil.
    static func score(_ text: String, words: [String]? = nil, query: (required: [String], cooking: [String])) -> Double? {
        let hay = words ?? tokens(text)
        guard !query.required.isEmpty || !query.cooking.isEmpty else { return nil }
        var score = 0.0
        for t in query.required {
            if hay.contains(t) { score += 10 }
            else if hay.contains(where: { $0.hasPrefix(t) }) { score += 7 }
            else if hay.contains(where: { matches(t, $0) }) { score += 4 }
            else { return nil }
        }
        if !query.cooking.isEmpty {
            if hay.contains(where: { query.cooking.contains($0) }) { score += 6 }
            else if query.required.isEmpty { return nil }
        }
        return score
    }
}
