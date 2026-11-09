import Foundation

/// Looks up a scanned barcode in Open Food Facts (a free, open food database).
/// Only the barcode number is sent. Nothing about her or her logs leaves the phone.
enum OpenFoodFacts {
    enum LookupError: LocalizedError {
        case notFound, offline
        var errorDescription: String? {
            switch self {
            case .notFound: return "We couldn't find this barcode. You can add the food yourself."
            case .offline: return "Looking up barcodes needs an internet connection."
            }
        }
    }

    static func lookup(barcode: String) async throws -> FoodDraft {
        let fields = "product_name,product_name_en,brands,serving_size,serving_quantity,nutriments"
        guard let url = URL(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json?fields=\(fields)") else {
            throw LookupError.notFound
        }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Balance-iOS/1.0 (theuncubicle@gmail.com)", forHTTPHeaderField: "User-Agent")
        let data: Data
        do {
            (data, _) = try await URLSession.shared.data(for: request)
        } catch {
            throw LookupError.offline
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["status"] as? NSNumber)?.intValue == 1,
              let product = json["product"] as? [String: Any] else { throw LookupError.notFound }

        let n = product["nutriments"] as? [String: Any] ?? [:]
        func value(_ key: String) -> Double? {
            if let v = n[key] as? NSNumber { return v.doubleValue }
            if let s = n[key] as? String { return Double(s) }
            return nil
        }
        var kcal = value("energy-kcal_100g")
        if kcal == nil, let kj = value("energy_100g") { kcal = kj / 4.184 }
        guard let kcal else { throw LookupError.notFound }

        let name = (product["product_name_en"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? (product["product_name"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            ?? "Scanned food"
        let brand = (product["brands"] as? String)?.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? ""

        var portions: [Portion] = []
        let servingGrams = (product["serving_quantity"] as? NSNumber)?.doubleValue
            ?? Double((product["serving_quantity"] as? String) ?? "")
        if let servingGrams, servingGrams > 0 {
            let label = (product["serving_size"] as? String).map { "1 serving (\($0))" } ?? "1 serving (\(servingGrams.clean) g)"
            portions.append(Portion(label: label, grams: servingGrams))
        }

        var draft = FoodDraft(
            key: "barcode-\(barcode)", name: name, brand: brand, source: .barcode, barcode: barcode,
            baseLabel: "100 g", baseGrams: 100, kcal: kcal,
            protein: value("proteins_100g") ?? 0, carbs: value("carbohydrates_100g") ?? 0, fat: value("fat_100g") ?? 0,
            fiber: value("fiber_100g") ?? 0, sugar: value("sugars_100g") ?? 0,
            sodiumMg: (value("sodium_100g") ?? 0) * 1000, portions: portions)
        // Show the package serving first when there is one.
        if let serving = portions.first {
            let m = serving.grams / 100
            draft = FoodDraft(key: draft.key, name: name, brand: brand, source: .barcode, barcode: barcode,
                              baseLabel: serving.label, baseGrams: serving.grams,
                              kcal: draft.kcal * m, protein: draft.protein * m, carbs: draft.carbs * m, fat: draft.fat * m,
                              fiber: draft.fiber * m, sugar: draft.sugar * m, sodiumMg: draft.sodiumMg * m,
                              portions: [Portion(label: "100 g", grams: 100)])
        }
        return draft
    }
}
