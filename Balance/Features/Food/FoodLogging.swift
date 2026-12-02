import Foundation
import SwiftData

/// The one place food gets logged, edited and removed, so Apple Health always matches.
enum FoodLog {
    @discardableResult
    static func log(_ food: FoodDraft, multiplier: Double, amountLabel: String, meal: Meal, day: Date,
                    in context: ModelContext) -> FoodEntry {
        if food.source != .quick {
            let item = food.upsert(in: context)
            item.lastUsed = Date()
            item.useCount += 1
        }
        let entry = FoodEntry(day: day, meal: meal)
        entry.loggedAt = loggedTime(for: day, meal: meal)
        entry.apply(food, multiplier: multiplier, amountLabel: amountLabel)
        context.insert(entry)
        HealthManager.shared.save(food: entry)
        Task { @MainActor in WidgetSync.update(context); Reminders.scheduleSoon() }
        return entry
    }

    static func update(_ entry: FoodEntry, food: FoodDraft, multiplier: Double, amountLabel: String, meal: Meal) {
        entry.meal = meal
        entry.apply(food, multiplier: multiplier, amountLabel: amountLabel)
        HealthManager.shared.save(food: entry)
        if let context = entry.modelContext { Task { @MainActor in WidgetSync.update(context) } }
    }

    static func delete(_ entry: FoodEntry, in context: ModelContext) {
        let id = entry.id
        context.delete(entry)
        Task { await HealthManager.shared.deleteFood(id: id) }
        Task { @MainActor in WidgetSync.update(context) }
    }

    static func copy(_ entries: [FoodEntry], to day: Date, meal: Meal, in context: ModelContext) {
        for old in entries {
            let entry = FoodEntry(day: day, meal: meal)
            entry.loggedAt = loggedTime(for: day, meal: meal)
            entry.foodKey = old.foodKey; entry.name = old.name; entry.brand = old.brand
            entry.amountLabel = old.amountLabel; entry.multiplier = old.multiplier
            entry.kcal = old.kcal; entry.protein = old.protein; entry.carbs = old.carbs; entry.fat = old.fat
            entry.fiber = old.fiber; entry.sugar = old.sugar; entry.sodiumMg = old.sodiumMg
            context.insert(entry)
            HealthManager.shared.save(food: entry)
        }
    }

    /// Logging for today uses the current time; past days get a typical meal time.
    private static func loggedTime(for day: Date, meal: Meal) -> Date {
        if day.isToday { return Date() }
        let hour: Int
        switch meal {
        case .breakfast: hour = 8
        case .lunch: hour = 12
        case .dinner: hour = 18
        case .snacks: hour = 15
        }
        return Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: day) ?? day
    }

    /// Rebuilds something editable from a past entry.
    static func draft(for entry: FoodEntry, in context: ModelContext) -> (FoodDraft, Double) {
        let key = entry.foodKey
        if !key.isEmpty,
           let item = try? context.fetch(FetchDescriptor<FoodItem>(predicate: #Predicate { $0.key == key })).first {
            return (FoodDraft(item), entry.multiplier)
        }
        let m = max(entry.multiplier, 0.0001)
        let draft = FoodDraft(key: key.isEmpty ? "quick-\(entry.id)" : key, name: entry.name, brand: entry.brand,
                              source: key.isEmpty ? .quick : .custom,
                              baseLabel: entry.amountLabel.isEmpty ? "1 serving" : entry.amountLabel, baseGrams: nil,
                              kcal: entry.kcal / m, protein: entry.protein / m, carbs: entry.carbs / m, fat: entry.fat / m,
                              fiber: entry.fiber / m, sugar: entry.sugar / m, sodiumMg: entry.sodiumMg / m)
        return (draft, entry.multiplier)
    }
}
