import Foundation

/// Everyday drinks beyond coffee: soda, energy drinks, alcohol, tea, juice and milk.
/// Numbers are typical values for the standard serving shown, scaled by size.
enum DrinkKind: String, CaseIterable, Identifiable {
    case coffee, soda, energy, alcohol, tea, juice, water, milk
    var id: String { rawValue }

    var label: String {
        switch self {
        case .coffee: return "Coffee"
        case .soda: return "Soda"
        case .energy: return "Energy drink"
        case .alcohol: return "Alcohol"
        case .tea: return "Tea"
        case .juice: return "Juice & smoothies"
        case .water: return "Water"
        case .milk: return "Milk & shakes"
        }
    }

    var detail: String {
        switch self {
        case .coffee: return "Coffee shops or made at home"
        case .soda: return "Regular, diet and zero"
        case .energy: return "Caffeine tracked"
        case .alcohol: return "Beer, wine, spirits, cocktails"
        case .tea: return "Hot, iced, sweet or boba"
        case .juice: return "Sugar tracked"
        case .water: return "Counts toward your goal"
        case .milk: return "Protein shakes too"
        }
    }

    var symbol: String {
        switch self {
        case .coffee: return "cup.and.saucer.fill"
        case .soda: return "takeoutbag.and.cup.and.straw.fill"
        case .energy: return "bolt.fill"
        case .alcohol: return "wineglass.fill"
        case .tea: return "leaf.fill"
        case .juice: return "carrot.fill"
        case .water: return "drop.fill"
        case .milk: return "mug.fill"
        }
    }

    var colorHex: UInt32 {
        switch self {
        case .coffee: return 0x8A5A3C
        case .soda: return 0xC0392B
        case .energy: return 0xC2860E
        case .alcohol: return 0x7A3E8E
        case .tea: return 0x2E8A5A
        case .juice: return 0xD2691E
        case .water: return 0x3B8FD9
        case .milk: return 0x56686C
        }
    }

    /// The second picker's heading ("Style" for beer, "Flavor" for soda…).
    var groupsTitle: String { self == .alcohol ? "Type" : "Kind" }

    var groups: [DrinkGroup] { DrinkCatalog.groups(for: self) }
}

/// One drink option, with nutrition for its reference serving.
struct DrinkOption: Identifiable, Hashable {
    let id: String
    let name: String
    /// The serving these numbers are for, in fluid ounces.
    let refOz: Double
    let kcal: Double
    var carbs: Double = 0
    var sugar: Double = 0
    var protein: Double = 0
    var fat: Double = 0
    var caffeine: Double = 0
    /// US standard drinks in the reference serving.
    var alcohol: Double = 0
    /// Per-serving drinks (cocktails) don't scale by size.
    var perServing = false

    func scaled(oz: Double) -> (kcal: Double, carbs: Double, sugar: Double, protein: Double, fat: Double, caffeine: Double, alcohol: Double) {
        let k = perServing ? 1 : oz / refOz
        return (kcal * k, carbs * k, sugar * k, protein * k, fat * k, caffeine * k, alcohol * k)
    }
}

/// A group of options with the sizes that fit them (beer, wine, spirits…).
struct DrinkGroup: Identifiable, Hashable {
    let id: String
    let name: String
    let options: [DrinkOption]
    /// Sizes in fluid ounces with names.
    let sizes: [(String, Double)]
    var defaultSize = 0

    static func == (a: DrinkGroup, b: DrinkGroup) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum DrinkCatalog {
    private static let canSizes: [(String, Double)] = [("Mini can (7.5 oz)", 7.5), ("Can (12 oz)", 12), ("Bottle (16.9 oz)", 16.9),
                                                       ("Bottle (20 oz)", 20), ("Fountain (32 oz)", 32), ("Fountain (44 oz)", 44)]
    private static let glassSizes: [(String, Double)] = [("Small glass (8 oz)", 8), ("Bottle (12 oz)", 12), ("Large (16 oz)", 16), ("Bottle (20 oz)", 20)]

    static func groups(for kind: DrinkKind) -> [DrinkGroup] {
        switch kind {
        case .soda:
            return [DrinkGroup(id: "soda", name: "Soda", options: [
                DrinkOption(id: "cola", name: "Cola", refOz: 12, kcal: 140, carbs: 39, sugar: 39, caffeine: 34),
                DrinkOption(id: "diet-cola", name: "Diet or zero cola", refOz: 12, kcal: 0, caffeine: 40),
                DrinkOption(id: "pepper", name: "Pepper-style (like Dr Pepper)", refOz: 12, kcal: 150, carbs: 40, sugar: 40, caffeine: 41),
                DrinkOption(id: "citrus", name: "Citrus (like Mountain Dew)", refOz: 12, kcal: 170, carbs: 46, sugar: 46, caffeine: 54),
                DrinkOption(id: "lemon-lime", name: "Lemon-lime", refOz: 12, kcal: 140, carbs: 38, sugar: 38),
                DrinkOption(id: "root-beer", name: "Root beer", refOz: 12, kcal: 160, carbs: 43, sugar: 43),
                DrinkOption(id: "orange", name: "Orange soda", refOz: 12, kcal: 160, carbs: 44, sugar: 44),
                DrinkOption(id: "ginger-ale", name: "Ginger ale", refOz: 12, kcal: 120, carbs: 32, sugar: 32),
                DrinkOption(id: "diet-other", name: "Diet or zero (no caffeine)", refOz: 12, kcal: 0),
                DrinkOption(id: "sparkling", name: "Sparkling water (unsweetened)", refOz: 12, kcal: 0),
                DrinkOption(id: "prebiotic", name: "Prebiotic soda (like Poppi/Olipop)", refOz: 12, kcal: 35, carbs: 12, sugar: 5),
            ], sizes: canSizes, defaultSize: 1)]
        case .energy:
            return [DrinkGroup(id: "energy", name: "Energy drink", options: [
                DrinkOption(id: "energy-original", name: "Original (like Monster/Red Bull)", refOz: 16, kcal: 220, carbs: 56, sugar: 54, caffeine: 160),
                DrinkOption(id: "energy-zero", name: "Sugar-free or zero", refOz: 16, kcal: 10, carbs: 3, caffeine: 160),
                DrinkOption(id: "energy-performance", name: "Fitness energy (like Celsius/Bang)", refOz: 12, kcal: 10, carbs: 2, caffeine: 200),
                DrinkOption(id: "energy-high", name: "High caffeine (300 mg, like Ghost/C4)", refOz: 16, kcal: 5, carbs: 1, caffeine: 300),
                DrinkOption(id: "energy-shot", name: "Energy shot (2 oz)", refOz: 1.93, kcal: 5, caffeine: 200, perServing: true),
            ], sizes: [("Small can (8.4 oz)", 8.4), ("Slim can (12 oz)", 12), ("Tall can (16 oz)", 16), ("Big can (24 oz)", 24)], defaultSize: 2)]
        case .alcohol:
            return [
                DrinkGroup(id: "beer", name: "Beer", options: [
                    DrinkOption(id: "beer-light", name: "Light (like Michelob Ultra, Bud Light)", refOz: 12, kcal: 100, carbs: 5, alcohol: 0.95),
                    DrinkOption(id: "beer-regular", name: "Regular lager", refOz: 12, kcal: 150, carbs: 13, alcohol: 1),
                    DrinkOption(id: "beer-ipa", name: "IPA", refOz: 12, kcal: 200, carbs: 16, alcohol: 1.35),
                    DrinkOption(id: "beer-stout", name: "Stout or porter", refOz: 12, kcal: 210, carbs: 18, alcohol: 1.2),
                    DrinkOption(id: "beer-wheat", name: "Wheat or amber", refOz: 12, kcal: 170, carbs: 14, alcohol: 1.05),
                    DrinkOption(id: "beer-na", name: "Non-alcoholic", refOz: 12, kcal: 60, carbs: 13, sugar: 3),
                ], sizes: [("Can or bottle (12 oz)", 12), ("Pint (16 oz)", 16), ("Tallboy (19.2 oz)", 19.2), ("Large (24 oz)", 24)]),
                DrinkGroup(id: "wine", name: "Wine", options: [
                    DrinkOption(id: "wine-red", name: "Red", refOz: 5, kcal: 125, carbs: 4, sugar: 1, alcohol: 1),
                    DrinkOption(id: "wine-white", name: "White", refOz: 5, kcal: 120, carbs: 4, sugar: 1.5, alcohol: 1),
                    DrinkOption(id: "wine-rose", name: "Rosé", refOz: 5, kcal: 125, carbs: 6, sugar: 3, alcohol: 1),
                    DrinkOption(id: "wine-sparkling", name: "Sparkling or prosecco", refOz: 5, kcal: 110, carbs: 3, sugar: 2, alcohol: 0.95),
                    DrinkOption(id: "wine-sweet", name: "Sweet or dessert wine", refOz: 3, kcal: 140, carbs: 12, sugar: 10, alcohol: 0.85),
                ], sizes: [("Standard glass (5 oz)", 5), ("Generous glass (6 oz)", 6), ("Large glass (9 oz)", 9)]),
                DrinkGroup(id: "spirit", name: "Spirit", options: [
                    DrinkOption(id: "spirit-vodka", name: "Vodka", refOz: 1.5, kcal: 97, alcohol: 1),
                    DrinkOption(id: "spirit-whiskey", name: "Whiskey or bourbon", refOz: 1.5, kcal: 105, alcohol: 1),
                    DrinkOption(id: "spirit-tequila", name: "Tequila", refOz: 1.5, kcal: 97, alcohol: 1),
                    DrinkOption(id: "spirit-rum", name: "Rum", refOz: 1.5, kcal: 97, alcohol: 1),
                    DrinkOption(id: "spirit-gin", name: "Gin", refOz: 1.5, kcal: 110, alcohol: 1),
                ], sizes: [("Shot (1.5 oz)", 1.5), ("Double (3 oz)", 3)]),
                DrinkGroup(id: "cocktail", name: "Cocktail", options: [
                    DrinkOption(id: "c-margarita", name: "Margarita", refOz: 8, kcal: 275, carbs: 36, sugar: 32, alcohol: 1.7, perServing: true),
                    DrinkOption(id: "c-vodka-soda", name: "Vodka soda", refOz: 8, kcal: 100, alcohol: 1, perServing: true),
                    DrinkOption(id: "c-rum-coke", name: "Rum and cola", refOz: 8, kcal: 185, carbs: 22, sugar: 22, alcohol: 1, perServing: true),
                    DrinkOption(id: "c-gin-tonic", name: "Gin and tonic", refOz: 8, kcal: 170, carbs: 15, sugar: 14, alcohol: 1, perServing: true),
                    DrinkOption(id: "c-mule", name: "Moscow mule", refOz: 8, kcal: 180, carbs: 18, sugar: 16, alcohol: 1.2, perServing: true),
                    DrinkOption(id: "c-mojito", name: "Mojito", refOz: 8, kcal: 220, carbs: 26, sugar: 24, alcohol: 1.2, perServing: true),
                    DrinkOption(id: "c-old-fashioned", name: "Old fashioned", refOz: 3, kcal: 160, carbs: 4, sugar: 4, alcohol: 1.4, perServing: true),
                    DrinkOption(id: "c-pina", name: "Piña colada", refOz: 9, kcal: 450, carbs: 60, sugar: 55, fat: 6, alcohol: 1.3, perServing: true),
                    DrinkOption(id: "c-mimosa", name: "Mimosa", refOz: 6, kcal: 90, carbs: 9, sugar: 7, alcohol: 0.6, perServing: true),
                    DrinkOption(id: "c-bloody", name: "Bloody Mary", refOz: 8, kcal: 120, carbs: 7, sugar: 5, alcohol: 1, perServing: true),
                ], sizes: [("1 drink", 1)]),
                DrinkGroup(id: "seltzer", name: "Seltzer & cider", options: [
                    DrinkOption(id: "hard-seltzer", name: "Hard seltzer", refOz: 12, kcal: 100, carbs: 2, sugar: 1, alcohol: 1),
                    DrinkOption(id: "hard-cider", name: "Hard cider", refOz: 12, kcal: 200, carbs: 22, sugar: 20, alcohol: 1),
                    DrinkOption(id: "canned-cocktail", name: "Canned cocktail", refOz: 12, kcal: 150, carbs: 10, sugar: 8, alcohol: 1.2),
                ], sizes: [("Can (12 oz)", 12), ("Tall can (16 oz)", 16), ("Large (24 oz)", 24)]),
            ]
        case .tea:
            return [DrinkGroup(id: "tea", name: "Tea", options: [
                DrinkOption(id: "tea-black", name: "Black tea, unsweetened", refOz: 8, kcal: 2, caffeine: 47),
                DrinkOption(id: "tea-green", name: "Green tea, unsweetened", refOz: 8, kcal: 2, caffeine: 28),
                DrinkOption(id: "tea-herbal", name: "Herbal tea", refOz: 8, kcal: 2),
                DrinkOption(id: "tea-sweet", name: "Sweet tea", refOz: 16, kcal: 180, carbs: 46, sugar: 44, caffeine: 40),
                DrinkOption(id: "tea-bottled", name: "Bottled sweetened tea", refOz: 16, kcal: 140, carbs: 36, sugar: 34, caffeine: 25),
                DrinkOption(id: "tea-boba", name: "Boba milk tea", refOz: 16, kcal: 300, carbs: 56, sugar: 38, protein: 3, fat: 7, caffeine: 40),
                DrinkOption(id: "tea-chai", name: "Chai latte", refOz: 12, kcal: 190, carbs: 33, sugar: 32, protein: 5, fat: 4, caffeine: 70),
            ], sizes: [("Cup (8 oz)", 8), ("Medium (12 oz)", 12), ("Large (16 oz)", 16), ("Bottle (18.5 oz)", 18.5), ("Extra large (24 oz)", 24)], defaultSize: 0)]
        case .juice:
            return [DrinkGroup(id: "juice", name: "Juice & smoothies", options: [
                DrinkOption(id: "oj", name: "Orange juice", refOz: 8, kcal: 110, carbs: 26, sugar: 21, protein: 2),
                DrinkOption(id: "apple", name: "Apple juice", refOz: 8, kcal: 115, carbs: 28, sugar: 24),
                DrinkOption(id: "lemonade", name: "Lemonade", refOz: 8, kcal: 120, carbs: 31, sugar: 28),
                DrinkOption(id: "sports", name: "Sports drink", refOz: 20, kcal: 140, carbs: 36, sugar: 34),
                DrinkOption(id: "sports-zero", name: "Sports drink, zero sugar", refOz: 20, kcal: 5),
                DrinkOption(id: "coconut", name: "Coconut water", refOz: 8, kcal: 45, carbs: 11, sugar: 6),
                DrinkOption(id: "smoothie-fruit", name: "Fruit smoothie", refOz: 16, kcal: 250, carbs: 58, sugar: 45, protein: 4, fat: 1),
                DrinkOption(id: "smoothie-green", name: "Green smoothie", refOz: 16, kcal: 180, carbs: 38, sugar: 26, protein: 4, fat: 2),
                DrinkOption(id: "smoothie-protein", name: "Protein smoothie", refOz: 16, kcal: 300, carbs: 40, sugar: 28, protein: 25, fat: 5),
            ], sizes: glassSizes + [("Smoothie shop (24 oz)", 24)], defaultSize: 0)]
        case .milk:
            return [DrinkGroup(id: "milk", name: "Milk & shakes", options: [
                DrinkOption(id: "milk-whole", name: "Whole milk", refOz: 8, kcal: 150, carbs: 12, sugar: 12, protein: 8, fat: 8),
                DrinkOption(id: "milk-2", name: "2% milk", refOz: 8, kcal: 120, carbs: 12, sugar: 12, protein: 8, fat: 5),
                DrinkOption(id: "milk-skim", name: "Skim milk", refOz: 8, kcal: 80, carbs: 12, sugar: 12, protein: 8),
                DrinkOption(id: "milk-oat", name: "Oat milk", refOz: 8, kcal: 120, carbs: 16, sugar: 7, protein: 3, fat: 5),
                DrinkOption(id: "milk-almond", name: "Almond milk, unsweetened", refOz: 8, kcal: 30, carbs: 1, protein: 1, fat: 2.5),
                DrinkOption(id: "milk-chocolate", name: "Chocolate milk", refOz: 8, kcal: 190, carbs: 30, sugar: 24, protein: 8, fat: 5),
                DrinkOption(id: "shake-protein", name: "Protein shake (ready to drink)", refOz: 11, kcal: 160, carbs: 5, sugar: 1, protein: 30, fat: 3),
                DrinkOption(id: "shake-milk", name: "Milkshake", refOz: 16, kcal: 600, carbs: 80, sugar: 70, protein: 12, fat: 25),
            ], sizes: [("Cup (8 oz)", 8), ("Bottle (11 oz)", 11), ("Large (16 oz)", 16), ("Extra large (24 oz)", 24)], defaultSize: 0)]
        case .coffee, .water:
            return []
        }
    }

    /// Rough caffeine for a coffee-shop order.
    static func coffeeCaffeine(base: DrinkBase, oz: Double, shots: Int) -> Double {
        switch base {
        case .brewed, .icedCoffee: return oz * 12
        case .coldBrew, .nitro: return oz * 13
        case .chai: return oz * 4
        case .matcha: return oz * 5
        case .tea, .teaLatte: return oz * 3
        case .refresher: return oz * 3
        case .energy: return oz * 10
        case .hotChocolate: return 0
        default: return Double(shots) * 75
        }
    }
}
