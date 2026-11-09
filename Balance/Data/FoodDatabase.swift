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
                        commas: name.filter { $0 == "," }.count)
        }
    }

    /// Best matches for a search. Every word typed must appear in the name.
    func search(_ query: String, limit: Int = 60) -> [FoodDraft] {
        let tokens = query.lowercased()
            .folding(options: .diacriticInsensitive, locale: nil)
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard let first = tokens.first else { return [] }
        var scored: [(Double, Food)] = []
        for food in foods {
            guard tokens.allSatisfy({ food.search.contains($0) }) else { continue }
            var score = 0.0
            if food.search.hasPrefix(first) { score += 40 }
            if food.search.hasPrefix(tokens.joined(separator: " ")) { score += 20 }
            if food.search.contains(", raw") || food.search.contains("raw") { score += 4 }
            score -= Double(food.commas) * 6
            score -= Double(food.search.count) * 0.12
            scored.append((score, food))
        }
        return scored.sorted { $0.0 > $1.0 }.prefix(limit).map { Self.draft($0.1) }
    }

    static func draft(_ f: Food) -> FoodDraft {
        FoodDraft(key: "usda-\(f.id)", name: f.name, source: .usda, baseLabel: "100 g", baseGrams: 100,
                  kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat,
                  fiber: f.fiber, sugar: f.sugar, sodiumMg: f.sodium, portions: f.portions)
    }
}
