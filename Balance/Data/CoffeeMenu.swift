import Foundation

// Coffee shops: drinks are built from each chain's standard recipe (cup size, espresso shots,
// milk, syrup pumps, whip), the same way the chains calculate their own nutrition. That lets her
// change the milk, pumps, shots and toppings and see the numbers update. Results are estimates
// and can differ a little from a chain's printed numbers.

struct Nutrients: Hashable {
    var kcal = 0.0, fat = 0.0, carbs = 0.0, protein = 0.0, sugar = 0.0, sodium = 0.0

    static func + (a: Nutrients, b: Nutrients) -> Nutrients {
        Nutrients(kcal: a.kcal + b.kcal, fat: a.fat + b.fat, carbs: a.carbs + b.carbs,
                  protein: a.protein + b.protein, sugar: a.sugar + b.sugar, sodium: a.sodium + b.sodium)
    }
    static func * (a: Nutrients, k: Double) -> Nutrients {
        Nutrients(kcal: a.kcal * k, fat: a.fat * k, carbs: a.carbs * k, protein: a.protein * k, sugar: a.sugar * k, sodium: a.sodium * k)
    }
}

// MARK: - Ingredients

enum Milk: String, CaseIterable, Identifiable, Codable {
    case whole, twoPercent, nonfat, oat, almond, coconut, soy, halfAndHalf, heavyCream, none
    var id: String { rawValue }
    var label: String {
        switch self {
        case .whole: return "Whole milk"
        case .twoPercent: return "2% milk"
        case .nonfat: return "Nonfat milk"
        case .oat: return "Oat milk"
        case .almond: return "Almond milk"
        case .coconut: return "Coconut milk"
        case .soy: return "Soy milk"
        case .halfAndHalf: return "Half & half (breve)"
        case .heavyCream: return "Heavy cream"
        case .none: return "No milk"
        }
    }
    /// Per fluid ounce.
    var perOz: Nutrients {
        switch self {
        case .whole: return Nutrients(kcal: 18.6, fat: 1.0, carbs: 1.5, protein: 1.0, sugar: 1.5, sodium: 13)
        case .twoPercent: return Nutrients(kcal: 15.3, fat: 0.6, carbs: 1.5, protein: 1.0, sugar: 1.5, sodium: 13)
        case .nonfat: return Nutrients(kcal: 10.4, fat: 0, carbs: 1.5, protein: 1.0, sugar: 1.5, sodium: 13)
        case .oat: return Nutrients(kcal: 17.5, fat: 0.9, carbs: 2.0, protein: 0.4, sugar: 0.9, sodium: 13)
        case .almond: return Nutrients(kcal: 10, fat: 0.6, carbs: 1.0, protein: 0.2, sugar: 0.8, sodium: 20)
        case .coconut: return Nutrients(kcal: 10, fat: 0.6, carbs: 1.0, protein: 0.06, sugar: 0.9, sodium: 3)
        case .soy: return Nutrients(kcal: 16, fat: 0.6, carbs: 1.6, protein: 0.9, sugar: 1.2, sodium: 12)
        case .halfAndHalf: return Nutrients(kcal: 39, fat: 3.5, carbs: 1.3, protein: 0.9, sugar: 1.3, sodium: 12)
        case .heavyCream: return Nutrients(kcal: 100, fat: 11, carbs: 0.8, protein: 0.8, sugar: 0.8, sodium: 8)
        case .none: return Nutrients()
        }
    }
}

enum Flavor: String, CaseIterable, Identifiable, Codable {
    case vanilla, caramel, hazelnut, cinnamonDolce, toffeeNut, brownSugar, irishCream, peppermint, raspberry,
         coconut, chocolateMacadamia, pumpkin, classic, sugarFreeVanilla, sugarFree
    case mocha, whiteMocha, caramelSauce, pumpkinSauce, darkChocolate
    var id: String { rawValue }
    var label: String {
        switch self {
        case .vanilla: return "Vanilla"
        case .caramel: return "Caramel"
        case .hazelnut: return "Hazelnut"
        case .cinnamonDolce: return "Cinnamon"
        case .toffeeNut: return "Toffee nut"
        case .brownSugar: return "Brown sugar"
        case .irishCream: return "Irish cream"
        case .peppermint: return "Peppermint"
        case .raspberry: return "Raspberry"
        case .coconut: return "Coconut"
        case .chocolateMacadamia: return "Chocolate macadamia"
        case .pumpkin: return "Pumpkin spice"
        case .classic: return "Classic (plain sweetener)"
        case .sugarFreeVanilla: return "Sugar-free vanilla"
        case .sugarFree: return "Sugar-free syrup"
        case .mocha: return "Mocha sauce"
        case .whiteMocha: return "White chocolate sauce"
        case .caramelSauce: return "Caramel sauce"
        case .pumpkinSauce: return "Pumpkin sauce"
        case .darkChocolate: return "Dark chocolate sauce"
        }
    }
    var isSauce: Bool { [.mocha, .whiteMocha, .caramelSauce, .pumpkinSauce, .darkChocolate].contains(self) }
    var isSugarFree: Bool { self == .sugarFreeVanilla || self == .sugarFree }

    /// One pump, scaled by the chain's pump size.
    func perPump(_ chain: CoffeeChain) -> Nutrients {
        if isSugarFree { return Nutrients(kcal: 0, carbs: 0.5) }
        switch self {
        case .mocha, .darkChocolate: return Nutrients(kcal: 30, fat: 0.8, carbs: 6, protein: 0.8, sugar: 5, sodium: 5)
        case .whiteMocha: return Nutrients(kcal: 45, fat: 1.3, carbs: 8, protein: 0.5, sugar: 8, sodium: 30)
        case .caramelSauce: return Nutrients(kcal: 30, fat: 0.8, carbs: 6, sugar: 5, sodium: 25)
        case .pumpkinSauce: return Nutrients(kcal: 35, fat: 0.3, carbs: 8, protein: 0.5, sugar: 7, sodium: 15)
        default: return chain.syrupPump
        }
    }
}

// MARK: - Chains and sizes

struct CupSize: Hashable, Identifiable {
    var name: String
    var hotOz: Double?
    var icedOz: Double?
    var shots: Int
    var icedShots: Int
    var pumps: Int
    var icedPumps: Int
    var id: String { name }

    func oz(iced: Bool) -> Double? { iced ? icedOz : hotOz }
}

struct CoffeeChain: Identifiable, Hashable {
    let id: String
    let name: String
    let sizes: [CupSize]
    let defaultMilk: Milk
    let syrupPump: Nutrients
    let whip: Nutrients
    let menu: [DrinkRecipe]
    let food: [ChainFood]
    let note: String?
    /// Share of an iced cup that's milk in milk drinks (the rest is ice and espresso).
    var icedMilkFactor = 0.62

    /// The size to show in search results.
    var everydaySize: CupSize { sizes.count >= 3 ? sizes[sizes.count >= 4 ? 2 : 1] : sizes[0] }
}

// MARK: - Recipes

enum DrinkBase: String, Codable {
    case brewed, americano, latte, cappuccino, flatWhite, macchiato, espresso, breve, coldBrew, icedCoffee,
         chai, matcha, hotChocolate, tea, teaLatte, refresher, energy, blended, nitro
}

struct DrinkRecipe: Identifiable, Hashable {
    let id: String
    let name: String
    let base: DrinkBase
    var flavors: [Flavor] = []
    /// Share of the size's pumps for each flavor (1 = full pumps).
    var flavorShare: [Double] = []
    var whip = false
    var drizzle = false
    var sweetCream = false
    var hot = true
    var iced = true
    var milk: Milk? = nil
    var group: String = "Espresso drinks"
    var aliases: [String] = []
}

/// Bakery and breakfast items, per item, from the chain's published numbers where available.
struct ChainFood: Identifiable, Hashable {
    let name: String
    let kcal: Double
    let fat: Double
    let carbs: Double
    let protein: Double
    var sugar: Double = 0
    var sodium: Double = 0
    var group = "Food"
    var id: String { name }
}

/// What she picked in the drink builder.
struct DrinkOrder: Hashable {
    var chainID: String
    var recipeID: String
    var size: String
    var iced: Bool
    var milk: Milk
    var pumps: [Flavor: Int]
    var shots: Int
    var whip: Bool
    var drizzle: Bool
    var sweetCream: Bool
    var sweetenerPackets: Int = 0
    var extraMilkOz: Double = 0
}

// MARK: - Engine

enum CoffeeMenu {
    static var chains: [CoffeeChain] { CoffeeData.chains }

    static func chain(_ id: String) -> CoffeeChain? { chains.first { $0.id == id } }

    /// The standard order for a recipe at a size.
    static func standardOrder(chain: CoffeeChain, recipe: DrinkRecipe, size: CupSize, iced: Bool) -> DrinkOrder {
        let pumps = iced ? size.icedPumps : size.pumps
        var map: [Flavor: Int] = [:]
        for (i, f) in recipe.flavors.enumerated() {
            let share = i < recipe.flavorShare.count ? recipe.flavorShare[i] : 1
            map[f] = max(1, Int((Double(pumps) * share).rounded()))
        }
        if recipe.base == .icedCoffee && recipe.flavors.isEmpty && chain.id == "starbucks" { map[.classic] = pumps }
        var shots: Int
        switch recipe.base {
        case .latte, .cappuccino, .macchiato, .breve, .americano, .espresso, .chai, .matcha, .hotChocolate:
            shots = recipe.base == .chai || recipe.base == .matcha || recipe.base == .hotChocolate ? 0 : (iced ? size.icedShots : size.shots)
        case .flatWhite: shots = (iced ? size.icedShots : size.shots) + 1
        case .blended: shots = 0
        default: shots = 0
        }
        if recipe.id.contains("dirty") { shots = iced ? size.icedShots : size.shots }
        var order = DrinkOrder(chainID: chain.id, recipeID: recipe.id, size: size.name, iced: iced,
                               milk: recipe.milk ?? (usesMilk(recipe.base) ? chain.defaultMilk : .none),
                               pumps: map, shots: shots, whip: recipe.whip, drizzle: recipe.drizzle, sweetCream: recipe.sweetCream)
        if recipe.id == "th-double-double" {
            order.milk = .halfAndHalf
            order.extraMilkOz = 2.5
            order.sweetenerPackets = 2
        }
        return order
    }

    /// Sizes that exist for a drink served hot or iced (Trenta is only for iced coffee, tea and Refreshers).
    static func sizes(for recipe: DrinkRecipe, chain: CoffeeChain, iced: Bool) -> [CupSize] {
        chain.sizes.filter { size in
            guard size.oz(iced: iced) != nil else { return false }
            if size.name == "Trenta" { return [.icedCoffee, .coldBrew, .tea, .refresher].contains(recipe.base) }
            if recipe.base == .espresso { return size.name != "Venti" && size.name != "Large" }
            return true
        }
    }

    static func usesMilk(_ base: DrinkBase) -> Bool {
        [.latte, .cappuccino, .flatWhite, .macchiato, .breve, .chai, .matcha, .hotChocolate, .teaLatte, .blended].contains(base)
    }

    /// Nutrition for an order.
    static func nutrition(_ o: DrinkOrder) -> Nutrients {
        guard let chain = CoffeeMenu.chain(o.chainID), let recipe = chain.menu.first(where: { $0.id == o.recipeID }),
              let size = chain.sizes.first(where: { $0.name == o.size }) else { return Nutrients() }
        let cup = size.oz(iced: o.iced) ?? size.hotOz ?? size.icedOz ?? 12
        // Ice takes up about 40% of a cold cup.
        let liquid = o.iced ? cup * 0.6 : cup
        let pumpsTotal = Double(o.pumps.values.reduce(0, +))
        var n = Nutrients()

        let espresso = Nutrients(kcal: 5, carbs: 1, protein: 0.3, sodium: 5)
        n = n + espresso * Double(o.shots)

        var milkOz = 0.0
        switch recipe.base {
        case .latte, .macchiato, .breve, .matcha:
            milkOz = o.iced ? cup * chain.icedMilkFactor - Double(o.shots) : cup - 2 - Double(o.shots)
        case .cappuccino: milkOz = o.iced ? liquid * 0.6 : cup * 0.55
        case .flatWhite: milkOz = o.iced ? liquid * 0.75 : cup * 0.52
        case .chai, .teaLatte: milkOz = o.iced ? liquid * 0.45 : cup * 0.5
        case .refresher: milkOz = o.milk == .none ? 0 : liquid * 0.4
        case .hotChocolate: milkOz = o.iced ? liquid * 0.8 : cup - 3
        case .blended: milkOz = cup * 0.35
        default: milkOz = 0
        }
        milkOz = max(0, milkOz - pumpsTotal * 0.25) + o.extraMilkOz
        n = n + o.milk.perOz * milkOz

        switch recipe.base {
        case .brewed, .coldBrew, .icedCoffee, .americano, .nitro: n = n + Nutrients(kcal: 0.3, carbs: 0.05, protein: 0.03, sodium: 0.6) * liquid
        case .chai: n = n + Nutrients(kcal: 14.8, carbs: 3.6, protein: 0.1, sugar: 3.4, sodium: 5) * (o.iced ? liquid * 0.45 : cup * 0.5)
        case .matcha: n = n + Nutrients(kcal: 16, carbs: 4, protein: 0.3, sugar: 3.5) * Double(max(1, (o.iced ? size.icedPumps : size.pumps)))
        case .refresher: n = n + Nutrients(kcal: 9.4, carbs: 2.3, sugar: 2.1, sodium: 1) * (o.milk == .none ? liquid : liquid * 0.6)
        case .energy: n = n + Nutrients(kcal: 13, carbs: 3.2, sugar: 3.1, sodium: 20) * min(liquid, 8.4 * (cup >= 24 ? 2 : 1))
        case .blended: n = n + Nutrients(kcal: 35, carbs: 9, protein: 0, sugar: 8.5, sodium: 45) * Double(o.iced ? size.icedPumps : size.pumps)
        case .tea: break
        default: break
        }

        for (flavor, count) in o.pumps { n = n + flavor.perPump(chain) * Double(count) }
        if o.whip {
            let scale = cup / 16
            n = n + chain.whip * (recipe.base == .blended ? scale * 1.2 : scale)
        }
        if o.drizzle { n = n + Nutrients(kcal: 15, fat: 0.5, carbs: 2.5, sugar: 2, sodium: 10) }
        if o.sweetCream { n = n + Nutrients(kcal: 47, fat: 3.5, carbs: 4.5, protein: 0.4, sugar: 4.3, sodium: 8) * (cup >= 20 ? 2 : 1.5) }
        n = n + Nutrients(kcal: 15, carbs: 4, sugar: 4) * Double(o.sweetenerPackets)
        return n
    }

    static func title(_ o: DrinkOrder) -> String {
        guard let chain = CoffeeMenu.chain(o.chainID), let recipe = chain.menu.first(where: { $0.id == o.recipeID }) else { return "Coffee" }
        let temp = recipe.hot && recipe.iced ? (o.iced ? "Iced " : "") : ""
        return "\(temp)\(recipe.name)"
    }

    /// What changed from the standard recipe, for the log line.
    static func details(_ o: DrinkOrder) -> String {
        guard let chain = CoffeeMenu.chain(o.chainID), let recipe = chain.menu.first(where: { $0.id == o.recipeID }),
              let size = chain.sizes.first(where: { $0.name == o.size }) else { return o.size }
        let std = standardOrder(chain: chain, recipe: recipe, size: size, iced: o.iced)
        var parts = [o.size]
        if o.milk != std.milk { parts.append(o.milk.label) }
        for f in Set(o.pumps.keys).union(std.pumps.keys).sorted(by: { $0.rawValue < $1.rawValue }) {
            let now = o.pumps[f] ?? 0
            if now != (std.pumps[f] ?? 0) { parts.append(now == 0 ? "no \(f.label.lowercased())" : "\(now) \(f.label.lowercased())") }
        }
        if o.shots != std.shots { parts.append("\(o.shots) shot\(o.shots == 1 ? "" : "s")") }
        if o.whip != std.whip { parts.append(o.whip ? "whip" : "no whip") }
        if o.sweetCream != std.sweetCream { parts.append(o.sweetCream ? "sweet cream" : "no sweet cream") }
        if o.sweetenerPackets > 0 { parts.append("\(o.sweetenerPackets) sugar") }
        return parts.joined(separator: ", ")
    }

    static func draft(_ o: DrinkOrder) -> FoodDraft {
        let n = nutrition(o)
        let chainName = CoffeeMenu.chain(o.chainID)?.name ?? ""
        let key = "coffee-\(o.chainID)-\(o.recipeID)-" + details(o).lowercased().replacingOccurrences(of: " ", with: "")
            + (o.iced ? "-iced" : "")
        return FoodDraft(key: key, name: title(o), brand: chainName, source: .custom, baseLabel: details(o), baseGrams: nil,
                         kcal: n.kcal.rounded(), protein: n.protein.rounded(toPlaces: 1), carbs: n.carbs.rounded(toPlaces: 1),
                         fat: n.fat.rounded(toPlaces: 1), fiber: 0, sugar: n.sugar.rounded(toPlaces: 1), sodiumMg: n.sodium.rounded())
    }

    static func draft(food f: ChainFood, chain: CoffeeChain) -> FoodDraft {
        FoodDraft(key: "chainfood-\(chain.id)-\(f.name.lowercased().replacingOccurrences(of: " ", with: "-"))",
                  name: f.name, brand: chain.name, source: .custom, baseLabel: "1 item", baseGrams: nil,
                  kcal: f.kcal, protein: f.protein, carbs: f.carbs, fat: f.fat, sugar: f.sugar, sodiumMg: f.sodium)
    }

    // MARK: Search

    struct Hit: Identifiable, Hashable {
        enum Kind: Hashable { case drink(DrinkOrder), food(FoodDraft) }
        let kind: Kind
        let title: String
        let subtitle: String
        let kcal: Double
        let score: Double
        var id: String {
            switch kind {
            case .drink(let o): return "d-\(o.chainID)-\(o.recipeID)-\(o.iced)"
            case .food(let f): return f.key
            }
        }
    }

    /// Drinks and food matching a search, including the chain name ("starbucks latte", "dunkin donut").
    static func search(_ query: String, limit: Int = 12) -> [Hit] {
        let tokens = FoodSearch.tokens(query)
        guard !tokens.isEmpty else { return [] }
        var hits: [Hit] = []
        for chain in chains {
            let chainWords = FoodSearch.tokens(chain.name + " " + chain.id)
            let mentionsChain = tokens.contains { t in chainWords.contains { $0.hasPrefix(t) || t.hasPrefix($0) } }
            let rest = tokens.filter { t in !chainWords.contains { $0.hasPrefix(t) || t.hasPrefix($0) } }
            for recipe in chain.menu {
                let words = FoodSearch.tokens(recipe.name + " " + recipe.aliases.joined(separator: " ") + " " + recipe.group)
                guard rest.isEmpty ? mentionsChain : rest.allSatisfy({ t in words.contains { FoodSearch.matches(t, $0) } }) else { continue }
                if chain.id == "local" && !mentionsChain { continue }
                let wantsIced = tokens.contains("iced") || tokens.contains("cold")
                let iced = recipe.iced && (wantsIced || !recipe.hot)
                let size = chain.everydaySize
                let order = standardOrder(chain: chain, recipe: recipe, size: size, iced: iced)
                let n = nutrition(order)
                var score = mentionsChain ? 30.0 : 10
                if FoodSearch.tokens(recipe.name) == rest { score += 20 }
                score -= Double(recipe.name.count) * 0.1
                hits.append(Hit(kind: .drink(order), title: title(order), subtitle: "\(chain.name) · \(size.name)", kcal: n.kcal, score: score))
            }
            for f in chain.food {
                let words = FoodSearch.tokens(f.name + " " + f.group)
                guard rest.isEmpty ? mentionsChain : rest.allSatisfy({ t in words.contains { FoodSearch.matches(t, $0) } }) else { continue }
                var score = mentionsChain ? 28.0 : 8
                score -= Double(f.name.count) * 0.1
                let d = draft(food: f, chain: chain)
                hits.append(Hit(kind: .food(d), title: f.name, subtitle: "\(chain.name) · 1 item", kcal: f.kcal, score: score))
            }
        }
        return Array(hits.sorted { $0.score > $1.score }.prefix(limit))
    }
}
