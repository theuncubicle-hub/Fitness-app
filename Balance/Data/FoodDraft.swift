import Foundation
import SwiftData

/// A food being looked at before it's logged. Comes from the USDA list, a barcode,
/// or one of her saved foods. Nutrition is for one base serving.
struct FoodDraft: Identifiable, Hashable {
    var key: String
    var name: String
    var brand: String = ""
    var source: FoodSource
    var barcode: String?
    var baseLabel: String
    var baseGrams: Double?
    var kcal: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var fiber: Double = 0
    var sugar: Double = 0
    var sodiumMg: Double = 0
    var portions: [Portion] = []
    /// Nutrients the source didn't list ("fiber", "sugar", "sodium"…). Shown as — instead of 0.
    var unknown: Set<String> = []

    var id: String { key }

    init(key: String, name: String, brand: String = "", source: FoodSource, barcode: String? = nil,
         baseLabel: String, baseGrams: Double?, kcal: Double, protein: Double, carbs: Double, fat: Double,
         fiber: Double = 0, sugar: Double = 0, sodiumMg: Double = 0, portions: [Portion] = []) {
        self.key = key; self.name = name; self.brand = brand; self.source = source; self.barcode = barcode
        self.baseLabel = baseLabel; self.baseGrams = baseGrams
        self.kcal = kcal; self.protein = protein; self.carbs = carbs; self.fat = fat
        self.fiber = fiber; self.sugar = sugar; self.sodiumMg = sodiumMg; self.portions = portions
    }

    init(_ item: FoodItem) {
        self.init(key: item.key, name: item.name, brand: item.brand, source: item.source, barcode: item.barcode,
                  baseLabel: item.baseLabel, baseGrams: item.baseGrams, kcal: item.kcal, protein: item.protein,
                  carbs: item.carbs, fat: item.fat, fiber: item.fiber, sugar: item.sugar, sodiumMg: item.sodiumMg,
                  portions: item.portions)
        unknown = item.unknownNutrients
    }

    /// Serving choices shown in the picker.
    var servingOptions: [ServingOption] {
        var options = [ServingOption(label: baseLabel, multiplierPerUnit: 1, isGrams: false)]
        if let baseGrams, baseGrams > 0 {
            for p in portions where p.label != baseLabel {
                options.append(ServingOption(label: p.label, multiplierPerUnit: p.grams / baseGrams, isGrams: false))
            }
            options.append(ServingOption(label: "grams", multiplierPerUnit: 1 / baseGrams, isGrams: true))
            options.append(ServingOption(label: "ounces", multiplierPerUnit: 28.3495 / baseGrams, isGrams: true))
        }
        return options
    }

    /// Saves (or refreshes) this food in her list of foods and returns it.
    @discardableResult
    func upsert(in context: ModelContext) -> FoodItem {
        let key = self.key
        let existing = try? context.fetch(FetchDescriptor<FoodItem>(predicate: #Predicate { $0.key == key })).first
        let item = existing ?? FoodItem(key: key, name: name, brand: brand, source: source)
        if existing == nil { context.insert(item) }
        item.name = name; item.brand = brand; item.barcode = barcode
        item.baseLabel = baseLabel; item.baseGrams = baseGrams
        item.kcal = kcal; item.protein = protein; item.carbs = carbs; item.fat = fat
        item.fiber = fiber; item.sugar = sugar; item.sodiumMg = sodiumMg
        item.portions = portions
        item.unknownNutrients = unknown
        return item
    }
}

struct ServingOption: Hashable, Identifiable {
    var label: String
    /// Base servings per one unit of this option.
    var multiplierPerUnit: Double
    var isGrams: Bool
    var id: String { label }
}

extension FoodEntry {
    /// Fills the entry with totals for `multiplier` base servings of `food`.
    func apply(_ food: FoodDraft, multiplier: Double, amountLabel: String) {
        foodKey = food.key
        name = food.name
        brand = food.brand
        self.amountLabel = amountLabel
        self.multiplier = multiplier
        kcal = food.kcal * multiplier
        protein = food.protein * multiplier
        carbs = food.carbs * multiplier
        fat = food.fat * multiplier
        fiber = food.fiber * multiplier
        sugar = food.sugar * multiplier
        sodiumMg = food.sodiumMg * multiplier
        unknownNutrients = food.unknown
    }
}
