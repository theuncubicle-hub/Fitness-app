import Foundation
import SQLite3

/// US grocery products from USDA Branded Foods and Open Food Facts, plus chain-restaurant menu items
/// from NYC Health's MenuStat, all stored in the app. Scans and searches run here first, offline.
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
        let sql = "SELECT name, brand, label, grams, kcal, p, c, f, fib, sug, na, upc, \(srcColumn) FROM b WHERE upc = ?"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_int64(stmt, 1, number)
        guard sqlite3_step(stmt) == SQLITE_ROW else { return nil }
        return Self.draft(from: stmt, digits: digits)
    }

    /// "b.src" when the list records where each product came from, else a stand-in so older lists still work.
    private lazy var srcColumn: String = {
        guard let db else { return "'usda'" }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT src FROM b LIMIT 1", -1, &stmt, nil) == SQLITE_OK else { return "'usda'" }
        return "b.src"
    }()

    /// Whether this copy of the list has the name index (older builds only had barcodes).
    private lazy var hasNameIndex: Bool = {
        guard let db else { return false }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master WHERE name = 's'", -1, &stmt, nil) == SQLITE_OK else { return false }
        return sqlite3_step(stmt) == SQLITE_ROW
    }()

    /// Grocery products whose name or brand matches every word she typed (the last word can be partial).
    func search(_ query: String, limit: Int = 25) -> [FoodDraft] {
        let words = FoodSearch.normalize(query).split(separator: " ").map(String.init)
            .filter { !$0.isEmpty && !FoodSearch.stopWords.contains($0) }
        guard !words.isEmpty else { return [] }
        let match = words.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"*" }.joined(separator: " ")
        lock.lock(); defer { lock.unlock() }
        guard let db, hasNameIndex else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = """
        SELECT b.name, b.brand, b.label, b.grams, b.kcal, b.p, b.c, b.f, b.fib, b.sug, b.na, b.upc, \(srcColumn)
        FROM s JOIN b ON b.upc = s.rowid WHERE s MATCH ? ORDER BY bm25(s, 3.0, 1.0) LIMIT ?
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, match, -1, transient)
        sqlite3_bind_int(stmt, 2, Int32(limit))
        var out: [FoodDraft] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            let digits = String(sqlite3_column_int64(stmt, 11))
            if let d = Self.draft(from: stmt, digits: digits) { out.append(d) }
        }
        return out
    }

    /// Whether this copy has restaurant menu items (table r, from MenuStat).
    private lazy var hasMenus: Bool = {
        guard let db else { return false }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_prepare_v2(db, "SELECT 1 FROM sqlite_master WHERE name = 'rs'", -1, &stmt, nil) == SQLITE_OK else { return false }
        return sqlite3_step(stmt) == SQLITE_ROW
    }()

    /// Chain-restaurant menu items matching every word she typed, as served (one item each).
    func searchMenus(_ query: String, limit: Int = 20) -> [FoodDraft] {
        let words = FoodSearch.normalize(query).split(separator: " ").map(String.init)
            .filter { !$0.isEmpty && !FoodSearch.stopWords.contains($0) }
        guard !words.isEmpty else { return [] }
        let match = words.map { "\"" + $0.replacingOccurrences(of: "\"", with: "") + "\"*" }.joined(separator: " ")
        lock.lock(); defer { lock.unlock() }
        guard let db, hasMenus else { return [] }
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = """
        SELECT r.id, r.restaurant, r.name, r.label, r.grams, r.kcal, r.p, r.c, r.f, r.fib, r.sug, r.na, r.year
        FROM rs JOIN r ON r.id = rs.rowid WHERE rs MATCH ? ORDER BY bm25(rs, 3.0, 2.0) LIMIT ?
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, match, -1, transient)
        sqlite3_bind_int(stmt, 2, Int32(limit))
        var out: [FoodDraft] = []
        while sqlite3_step(stmt) == SQLITE_ROW {
            func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
            func real(_ i: Int32) -> Double? { sqlite3_column_type(stmt, i) == SQLITE_NULL ? nil : sqlite3_column_double(stmt, i) }
            var unknown = Set<String>()
            func value(_ i: Int32, _ key: String) -> Double {
                if let v = real(i) { return v }
                unknown.insert(key)
                return 0
            }
            let year = Int(sqlite3_column_int(stmt, 12))
            let grams = real(4)
            let label = text(3).isEmpty ? "1 item" : text(3)
            var draft = FoodDraft(key: "menu-\(sqlite3_column_int64(stmt, 0))", name: text(2),
                                  brand: text(1) + (year > 0 ? " · \(year) menu" : ""), source: .usda,
                                  baseLabel: label, baseGrams: grams, kcal: real(5) ?? 0,
                                  protein: value(6, "protein"), carbs: value(7, "carbs"), fat: value(8, "fat"),
                                  fiber: value(9, "fiber"), sugar: value(10, "sugar"), sodiumMg: value(11, "sodium"))
            draft.unknown = unknown
            out.append(draft)
        }
        return out
    }

    /// Turns one row (name, brand, label, grams, kcal, p, c, f, fib, sug, na) into a food, serving first.
    private static func draft(from stmt: OpaquePointer?, digits: String) -> FoodDraft? {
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
        let fromOFF = text(12) == "off"
        var draft = FoodDraft(key: (fromOFF ? "off-" : "upc-") + digits, name: text(0).isEmpty ? "Scanned food" : text(0), brand: text(1), source: .barcode,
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
