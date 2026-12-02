import Foundation
import SQLite3

/// About 400,000 US grocery products from USDA Branded Foods, stored in the app.
/// Scans are looked up here first, offline; nothing is sent anywhere.
final class BarcodeDatabase: @unchecked Sendable {
    static let shared = BarcodeDatabase()
    /// She can let Balance also ask Open Food Facts online when a code isn't in the built-in list.
    static let onlineKey = "barcodeOnlineLookup"
    static var onlineAllowed: Bool { UserDefaults.standard.bool(forKey: onlineKey) }

    private var db: OpaquePointer?
    private let lock = NSLock()

    private init() {
        guard let url = Bundle.main.url(forResource: "barcodes", withExtension: "sqlite") else { return }
        if sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) != SQLITE_OK {
            db = nil
        }
    }

    var isAvailable: Bool { db != nil }

    var count: Int {
        lock.lock(); defer { lock.unlock() }
        guard let db else { return 0 }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM b", -1, &stmt, nil) == SQLITE_OK, sqlite3_step(stmt) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int64(stmt, 0))
    }

    func lookup(_ barcode: String) -> FoodDraft? {
        let digits = barcode.filter(\.isNumber)
        guard let number = Int64(digits) else { return nil }
        lock.lock(); defer { lock.unlock() }
        guard let db else { return nil }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT name, brand, label, grams, kcal, p, c, f, fib, sug, na FROM b WHERE upc = ?"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_int64(stmt, 1, number)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }

        func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
        func real(_ i: Int32) -> Double? { sqlite3_column_type(stmt, i) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, i) }

        var unknown = Set<String>()
        func value(_ i: Int32, _ key: String) -> Double {
            if let v = real(i) { return v }
            unknown.insert(key)
            return 0
        }
        let kcal = real(4) ?? 0
        let protein = value(5, "protein"), carbs = value(6, "carbs"), fat = value(7, "fat")
        let fiber = value(8, "fiber"), sugar = value(9, "sugar"), sodium = value(10, "sodium")
        var portions: [Portion] = []
        if let grams = real(3), grams > 0 {
            let label = text(2)
            portions.append(Portion(label: label.isEmpty ? "1 serving (\(grams.clean) g)" : "1 serving · \(label)", grams: grams))
        }
        var draft = FoodDraft(key: "upc-\(digits)", name: text(0).isEmpty ? "Scanned food" : text(0), brand: text(1), source: .barcode,
                              barcode: digits, baseLabel: "100 g", baseGrams: 100, kcal: kcal, protein: protein, carbs: carbs,
                              fat: fat, fiber: fiber, sugar: sugar, sodiumMg: sodium, portions: portions)
        draft.unknown = unknown
        // Show the serving first, like the label does.
        if let serving = portions.first, let grams = draft.baseGrams, grams > 0 {
            let k = serving.grams / grams
            draft = FoodDraft(key: draft.key, name: draft.name, brand: draft.brand, source: .barcode, barcode: digits,
                              baseLabel: serving.label, baseGrams: serving.grams, kcal: kcal * k, protein: protein * k, carbs: carbs * k,
                              fat: fat * k, fiber: fiber * k, sugar: sugar * k, sodiumMg: sodium * k,
                              portions: [Portion(label: "100 g", grams: 100)])
            draft.unknown = unknown
        }
        return draft
    }
}
