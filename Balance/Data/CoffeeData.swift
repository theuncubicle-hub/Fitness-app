import Foundation

/// Chain sizes, standard recipes and food. Drinks are calculated from recipes (see CoffeeMenu);
/// food numbers are approximate per-item values for each chain's common bakery and breakfast items.
enum CoffeeData {
    // MARK: Sizes

    static func threeSizes(_ hot: [Double], _ iced: [Double], shots: [Int] = [1, 2, 2], icedShots: [Int]? = nil,
                           pumps: [Int] = [2, 3, 4], icedPumps: [Int]? = nil, names: [String] = ["Small", "Medium", "Large"]) -> [CupSize] {
        (0..<3).map { i in
            CupSize(name: names[i], hotOz: hot[i], icedOz: iced[i], shots: shots[i], icedShots: (icedShots ?? shots)[i],
                    pumps: pumps[i], icedPumps: (icedPumps ?? pumps)[i])
        }
    }

    static let starbucksSizes: [CupSize] = [
        CupSize(name: "Short", hotOz: 8, icedOz: nil, shots: 1, icedShots: 1, pumps: 2, icedPumps: 2),
        CupSize(name: "Tall", hotOz: 12, icedOz: 12, shots: 1, icedShots: 1, pumps: 3, icedPumps: 3),
        CupSize(name: "Grande", hotOz: 16, icedOz: 16, shots: 2, icedShots: 2, pumps: 4, icedPumps: 4),
        CupSize(name: "Venti", hotOz: 20, icedOz: 24, shots: 2, icedShots: 3, pumps: 5, icedPumps: 6),
        CupSize(name: "Trenta", hotOz: nil, icedOz: 30, shots: 0, icedShots: 0, pumps: 0, icedPumps: 7),
    ]

    // MARK: Shared drink lists

    /// Drinks nearly every coffee shop makes.
    static func classics(prefix: String) -> [DrinkRecipe] {
        [
            DrinkRecipe(id: "\(prefix)-coffee", name: "Brewed Coffee", base: .brewed, iced: false, group: "Coffee", aliases: ["drip", "black coffee", "hot coffee"]),
            DrinkRecipe(id: "\(prefix)-iced-coffee", name: "Iced Coffee", base: .icedCoffee, hot: false, group: "Coffee"),
            DrinkRecipe(id: "\(prefix)-cold-brew", name: "Cold Brew", base: .coldBrew, hot: false, group: "Coffee"),
            DrinkRecipe(id: "\(prefix)-americano", name: "Americano", base: .americano, group: "Espresso drinks"),
            DrinkRecipe(id: "\(prefix)-espresso", name: "Espresso", base: .espresso, iced: false, group: "Espresso drinks", aliases: ["shot", "doppio"]),
            DrinkRecipe(id: "\(prefix)-latte", name: "Latte", base: .latte, aliases: ["caffe latte", "cafe latte"]),
            DrinkRecipe(id: "\(prefix)-vanilla-latte", name: "Vanilla Latte", base: .latte, flavors: [.vanilla]),
            DrinkRecipe(id: "\(prefix)-caramel-latte", name: "Caramel Latte", base: .latte, flavors: [.caramel]),
            DrinkRecipe(id: "\(prefix)-hazelnut-latte", name: "Hazelnut Latte", base: .latte, flavors: [.hazelnut]),
            DrinkRecipe(id: "\(prefix)-cappuccino", name: "Cappuccino", base: .cappuccino),
            DrinkRecipe(id: "\(prefix)-mocha", name: "Mocha", base: .latte, flavors: [.mocha], whip: true, aliases: ["caffe mocha", "chocolate"]),
            DrinkRecipe(id: "\(prefix)-white-mocha", name: "White Chocolate Mocha", base: .latte, flavors: [.whiteMocha], whip: true, aliases: ["white mocha"]),
            DrinkRecipe(id: "\(prefix)-caramel-macchiato", name: "Caramel Macchiato", base: .macchiato, flavors: [.vanilla], flavorShare: [0.75], drizzle: true),
            DrinkRecipe(id: "\(prefix)-chai", name: "Chai Latte", base: .chai, group: "Tea", aliases: ["chai tea"]),
            DrinkRecipe(id: "\(prefix)-matcha", name: "Matcha Latte", base: .matcha, group: "Tea", aliases: ["green tea latte"]),
            DrinkRecipe(id: "\(prefix)-hot-chocolate", name: "Hot Chocolate", base: .hotChocolate, flavors: [.mocha], whip: true, iced: false, group: "Other drinks", aliases: ["cocoa"]),
            DrinkRecipe(id: "\(prefix)-tea", name: "Hot or Iced Tea", base: .tea, group: "Tea", aliases: ["black tea", "green tea", "iced tea"]),
        ]
    }

    // MARK: Chains

    static let chains: [CoffeeChain] = [starbucks, dunkin, dutchBros, timHortons, peets, caribou, scooters, ziggis,
                                        humanBean, biggby, blackRifle, mccafe, generic]

    static let starbucks = CoffeeChain(
        id: "starbucks", name: "Starbucks", sizes: starbucksSizes, defaultMilk: .twoPercent,
        syrupPump: Nutrients(kcal: 20, carbs: 5, sugar: 5),
        whip: Nutrients(kcal: 70, fat: 7, carbs: 2, protein: 0.5, sugar: 2, sodium: 5),
        menu: [
            DrinkRecipe(id: "sb-coffee", name: "Pike Place Roast", base: .brewed, iced: false, group: "Coffee", aliases: ["brewed coffee", "drip", "blonde roast", "dark roast"]),
            DrinkRecipe(id: "sb-iced-coffee", name: "Iced Coffee", base: .icedCoffee, hot: false, group: "Coffee"),
            DrinkRecipe(id: "sb-cold-brew", name: "Cold Brew", base: .coldBrew, hot: false, group: "Coffee"),
            DrinkRecipe(id: "sb-vscb", name: "Vanilla Sweet Cream Cold Brew", base: .coldBrew, flavors: [.vanilla], flavorShare: [0.5], sweetCream: true, hot: false, group: "Coffee"),
            DrinkRecipe(id: "sb-salted-caramel-cold-brew", name: "Salted Caramel Cream Cold Brew", base: .coldBrew, flavors: [.caramel], flavorShare: [0.5], sweetCream: true, hot: false, group: "Coffee"),
            DrinkRecipe(id: "sb-nitro", name: "Nitro Cold Brew", base: .nitro, hot: false, group: "Coffee"),
            DrinkRecipe(id: "sb-americano", name: "Caffè Americano", base: .americano),
            DrinkRecipe(id: "sb-espresso", name: "Espresso", base: .espresso, iced: false, aliases: ["doppio", "shot"]),
            DrinkRecipe(id: "sb-latte", name: "Caffè Latte", base: .latte, aliases: ["latte"]),
            DrinkRecipe(id: "sb-vanilla-latte", name: "Vanilla Latte", base: .latte, flavors: [.vanilla]),
            DrinkRecipe(id: "sb-blonde-vanilla", name: "Blonde Vanilla Latte", base: .latte, flavors: [.vanilla]),
            DrinkRecipe(id: "sb-cinnamon-dolce", name: "Cinnamon Dolce Latte", base: .latte, flavors: [.cinnamonDolce], whip: true),
            DrinkRecipe(id: "sb-caramel-macchiato", name: "Caramel Macchiato", base: .macchiato, flavors: [.vanilla], flavorShare: [0.75], drizzle: true),
            DrinkRecipe(id: "sb-cappuccino", name: "Cappuccino", base: .cappuccino),
            DrinkRecipe(id: "sb-flat-white", name: "Flat White", base: .flatWhite, milk: .whole),
            DrinkRecipe(id: "sb-mocha", name: "Caffè Mocha", base: .latte, flavors: [.mocha], whip: true, aliases: ["mocha"]),
            DrinkRecipe(id: "sb-white-mocha", name: "White Chocolate Mocha", base: .latte, flavors: [.whiteMocha], whip: true, aliases: ["white mocha"]),
            DrinkRecipe(id: "sb-psl", name: "Pumpkin Spice Latte", base: .latte, flavors: [.pumpkinSauce], whip: true, group: "Seasonal", aliases: ["psl", "pumpkin"]),
            DrinkRecipe(id: "sb-peppermint-mocha", name: "Peppermint Mocha", base: .latte, flavors: [.mocha, .peppermint], whip: true, group: "Seasonal"),
            DrinkRecipe(id: "sb-chestnut-praline", name: "Chestnut Praline Latte", base: .latte, flavors: [.toffeeNut], whip: true, group: "Seasonal"),
            DrinkRecipe(id: "sb-bsose", name: "Iced Brown Sugar Oatmilk Shaken Espresso", base: .latte, flavors: [.brownSugar], flavorShare: [0.75], hot: false, milk: .oat, aliases: ["shaken espresso", "brown sugar"]),
            DrinkRecipe(id: "sb-chai", name: "Chai Tea Latte", base: .chai, group: "Tea", aliases: ["chai"]),
            DrinkRecipe(id: "sb-dirty-chai", name: "Dirty Chai", base: .chai, group: "Tea"),
            DrinkRecipe(id: "sb-matcha", name: "Matcha Tea Latte", base: .matcha, group: "Tea", aliases: ["matcha", "green tea latte"]),
            DrinkRecipe(id: "sb-london-fog", name: "London Fog Tea Latte", base: .teaLatte, flavors: [.vanilla], flavorShare: [0.75], group: "Tea"),
            DrinkRecipe(id: "sb-iced-tea", name: "Iced Black or Green Tea", base: .tea, hot: false, group: "Tea", aliases: ["iced tea"]),
            DrinkRecipe(id: "sb-strawberry-acai", name: "Strawberry Açaí Refresher", base: .refresher, hot: false, group: "Refreshers", aliases: ["strawberry acai", "refresher"]),
            DrinkRecipe(id: "sb-pink-drink", name: "Pink Drink", base: .refresher, hot: false, milk: .coconut, group: "Refreshers"),
            DrinkRecipe(id: "sb-mango-dragonfruit", name: "Mango Dragonfruit Refresher", base: .refresher, hot: false, group: "Refreshers"),
            DrinkRecipe(id: "sb-dragon-drink", name: "Dragon Drink", base: .refresher, hot: false, milk: .coconut, group: "Refreshers"),
            DrinkRecipe(id: "sb-caramel-frap", name: "Caramel Frappuccino", base: .blended, flavors: [.caramel], flavorShare: [0.75], whip: true, drizzle: true, hot: false, milk: .whole, group: "Frappuccino", aliases: ["frap", "frappuccino"]),
            DrinkRecipe(id: "sb-mocha-frap", name: "Mocha Frappuccino", base: .blended, flavors: [.mocha], flavorShare: [0.75], whip: true, hot: false, milk: .whole, group: "Frappuccino", aliases: ["frap"]),
            DrinkRecipe(id: "sb-java-chip", name: "Java Chip Frappuccino", base: .blended, flavors: [.mocha], whip: true, hot: false, milk: .whole, group: "Frappuccino", aliases: ["frap"]),
            DrinkRecipe(id: "sb-vanilla-bean", name: "Vanilla Bean Crème Frappuccino", base: .blended, flavors: [.vanilla], flavorShare: [0.75], whip: true, hot: false, milk: .whole, group: "Frappuccino", aliases: ["frap"]),
            DrinkRecipe(id: "sb-hot-chocolate", name: "Hot Chocolate", base: .hotChocolate, flavors: [.mocha], whip: true, iced: false, group: "Other drinks"),
        ],
        food: [
            ChainFood(name: "Butter Croissant", kcal: 250, fat: 14, carbs: 27, protein: 5, sugar: 5, sodium: 320, group: "Bakery"),
            ChainFood(name: "Chocolate Croissant", kcal: 300, fat: 17, carbs: 31, protein: 6, sugar: 10, sodium: 250, group: "Bakery"),
            ChainFood(name: "Blueberry Muffin", kcal: 360, fat: 15, carbs: 52, protein: 5, sugar: 29, sodium: 270, group: "Bakery"),
            ChainFood(name: "Banana Nut Bread", kcal: 420, fat: 22, carbs: 52, protein: 6, sugar: 30, sodium: 320, group: "Bakery"),
            ChainFood(name: "Iced Lemon Loaf", kcal: 470, fat: 20, carbs: 68, protein: 5, sugar: 42, sodium: 360, group: "Bakery"),
            ChainFood(name: "Pumpkin Loaf", kcal: 410, fat: 15, carbs: 63, protein: 6, sugar: 39, sodium: 380, group: "Bakery"),
            ChainFood(name: "Cheese Danish", kcal: 290, fat: 16, carbs: 31, protein: 7, sugar: 10, sodium: 280, group: "Bakery"),
            ChainFood(name: "Birthday Cake Pop", kcal: 160, fat: 8, carbs: 22, protein: 1, sugar: 18, sodium: 70, group: "Bakery"),
            ChainFood(name: "Chocolate Chip Cookie", kcal: 370, fat: 18, carbs: 49, protein: 4, sugar: 29, sodium: 250, group: "Bakery"),
            ChainFood(name: "Plain Bagel", kcal: 280, fat: 1.5, carbs: 56, protein: 11, sugar: 4, sodium: 500, group: "Bakery"),
            ChainFood(name: "Everything Bagel", kcal: 290, fat: 2.5, carbs: 56, protein: 11, sugar: 4, sodium: 600, group: "Bakery"),
            ChainFood(name: "Bacon & Gruyère Egg Bites", kcal: 300, fat: 20, carbs: 9, protein: 19, sugar: 2, sodium: 680, group: "Breakfast"),
            ChainFood(name: "Egg White & Roasted Red Pepper Egg Bites", kcal: 170, fat: 8, carbs: 11, protein: 12, sugar: 3, sodium: 470, group: "Breakfast"),
            ChainFood(name: "Spinach, Feta & Egg White Wrap", kcal: 290, fat: 8, carbs: 34, protein: 20, sugar: 5, sodium: 840, group: "Breakfast"),
            ChainFood(name: "Turkey Bacon, Cheddar & Egg White Sandwich", kcal: 230, fat: 5, carbs: 28, protein: 17, sugar: 2, sodium: 560, group: "Breakfast"),
            ChainFood(name: "Bacon, Gouda & Egg Sandwich", kcal: 360, fat: 18, carbs: 33, protein: 18, sugar: 2, sodium: 770, group: "Breakfast"),
            ChainFood(name: "Sausage, Cheddar & Egg Sandwich", kcal: 480, fat: 29, carbs: 34, protein: 20, sugar: 3, sodium: 920, group: "Breakfast"),
            ChainFood(name: "Double-Smoked Bacon, Cheddar & Egg Sandwich", kcal: 500, fat: 28, carbs: 40, protein: 22, sugar: 6, sodium: 900, group: "Breakfast"),
            ChainFood(name: "Impossible Breakfast Sandwich", kcal: 420, fat: 22, carbs: 34, protein: 22, sugar: 4, sodium: 830, group: "Breakfast"),
            ChainFood(name: "Rolled & Steel-Cut Oatmeal", kcal: 160, fat: 2.5, carbs: 28, protein: 5, sugar: 0, sodium: 125, group: "Breakfast"),
            ChainFood(name: "Eggs & Cheddar Protein Box", kcal: 460, fat: 24, carbs: 40, protein: 22, sugar: 18, sodium: 500, group: "Lunch"),
        ],
        note: nil)

    static let dunkin = CoffeeChain(
        id: "dunkin", name: "Dunkin'",
        sizes: threeSizes([10, 14, 20], [16, 24, 32], shots: [1, 2, 3], pumps: [2, 3, 4], icedPumps: [2, 3, 4]),
        defaultMilk: .whole,
        syrupPump: Nutrients(kcal: 50, fat: 0.8, carbs: 10, protein: 0.8, sugar: 10, sodium: 20),
        whip: Nutrients(kcal: 60, fat: 5, carbs: 3, protein: 0.5, sugar: 3, sodium: 10),
        menu: [
            DrinkRecipe(id: "dd-coffee", name: "Original Blend Coffee", base: .brewed, iced: false, group: "Coffee", aliases: ["hot coffee", "brewed coffee", "drip"]),
            DrinkRecipe(id: "dd-iced-coffee", name: "Iced Coffee", base: .icedCoffee, hot: false, group: "Coffee"),
            DrinkRecipe(id: "dd-caramel-iced", name: "Caramel Swirl Iced Coffee", base: .icedCoffee, flavors: [.caramel], milk: .whole, group: "Coffee"),
            DrinkRecipe(id: "dd-french-vanilla-iced", name: "French Vanilla Swirl Iced Coffee", base: .icedCoffee, flavors: [.vanilla], group: "Coffee"),
            DrinkRecipe(id: "dd-cold-brew", name: "Cold Brew", base: .coldBrew, hot: false, group: "Coffee"),
            DrinkRecipe(id: "dd-sweet-cold-foam-cb", name: "Cold Brew with Sweet Cold Foam", base: .coldBrew, sweetCream: true, hot: false, group: "Coffee"),
            DrinkRecipe(id: "dd-americano", name: "Americano", base: .americano),
            DrinkRecipe(id: "dd-latte", name: "Latte", base: .latte),
            DrinkRecipe(id: "dd-caramel-craze", name: "Caramel Craze Signature Latte", base: .latte, flavors: [.caramel], whip: true, drizzle: true, group: "Signature lattes"),
            DrinkRecipe(id: "dd-cocoa-mocha", name: "Cocoa Mocha Signature Latte", base: .latte, flavors: [.mocha], whip: true, drizzle: true, group: "Signature lattes"),
            DrinkRecipe(id: "dd-hazelnut-latte", name: "Hazelnut Swirl Latte", base: .latte, flavors: [.hazelnut]),
            DrinkRecipe(id: "dd-french-vanilla-latte", name: "French Vanilla Swirl Latte", base: .latte, flavors: [.vanilla]),
            DrinkRecipe(id: "dd-macchiato", name: "Macchiato", base: .macchiato),
            DrinkRecipe(id: "dd-cappuccino", name: "Cappuccino", base: .cappuccino),
            DrinkRecipe(id: "dd-chai", name: "Chai Latte", base: .chai, group: "Tea"),
            DrinkRecipe(id: "dd-matcha", name: "Matcha Latte", base: .matcha, group: "Tea"),
            DrinkRecipe(id: "dd-hot-chocolate", name: "Hot Chocolate", base: .hotChocolate, flavors: [.mocha], iced: false, group: "Other drinks"),
            DrinkRecipe(id: "dd-refresher", name: "Strawberry Dragonfruit Refresher", base: .refresher, hot: false, group: "Refreshers", aliases: ["refresher"]),
            DrinkRecipe(id: "dd-frozen-coffee", name: "Frozen Coffee", base: .blended, flavors: [.classic], hot: false, milk: .whole, group: "Frozen", aliases: ["frozen"]),
            DrinkRecipe(id: "dd-frozen-chocolate", name: "Frozen Chocolate", base: .blended, flavors: [.mocha], whip: true, hot: false, milk: .whole, group: "Frozen"),
        ],
        food: [
            ChainFood(name: "Glazed Donut", kcal: 240, fat: 13, carbs: 33, protein: 3, sugar: 13, sodium: 270, group: "Donuts"),
            ChainFood(name: "Boston Kreme Donut", kcal: 300, fat: 16, carbs: 37, protein: 3, sugar: 17, sodium: 290, group: "Donuts"),
            ChainFood(name: "Chocolate Frosted Donut", kcal: 280, fat: 15, carbs: 33, protein: 3, sugar: 14, sodium: 280, group: "Donuts"),
            ChainFood(name: "Strawberry Frosted Donut", kcal: 280, fat: 15, carbs: 34, protein: 3, sugar: 15, sodium: 280, group: "Donuts"),
            ChainFood(name: "Jelly Donut", kcal: 250, fat: 11, carbs: 35, protein: 3, sugar: 15, sodium: 260, group: "Donuts"),
            ChainFood(name: "Old Fashioned Donut", kcal: 300, fat: 19, carbs: 29, protein: 3, sugar: 10, sodium: 320, group: "Donuts"),
            ChainFood(name: "Glazed Munchkin (1)", kcal: 60, fat: 3, carbs: 8, protein: 1, sugar: 3.5, sodium: 60, group: "Donuts"),
            ChainFood(name: "Blueberry Muffin", kcal: 460, fat: 15, carbs: 77, protein: 6, sugar: 44, sodium: 420, group: "Bakery"),
            ChainFood(name: "Coffee Cake Muffin", kcal: 590, fat: 24, carbs: 87, protein: 7, sugar: 52, sodium: 450, group: "Bakery"),
            ChainFood(name: "Plain Bagel", kcal: 300, fat: 2, carbs: 61, protein: 11, sugar: 6, sodium: 560, group: "Bakery"),
            ChainFood(name: "Everything Bagel", kcal: 350, fat: 5, carbs: 64, protein: 12, sugar: 6, sodium: 690, group: "Bakery"),
            ChainFood(name: "Bacon, Egg & Cheese on Croissant", kcal: 520, fat: 34, carbs: 37, protein: 19, sugar: 6, sodium: 1050, group: "Breakfast"),
            ChainFood(name: "Sausage, Egg & Cheese on English Muffin", kcal: 480, fat: 30, carbs: 30, protein: 21, sugar: 2, sodium: 1030, group: "Breakfast"),
            ChainFood(name: "Bacon, Egg & Cheese Wake-Up Wrap", kcal: 210, fat: 13, carbs: 13, protein: 10, sugar: 1, sodium: 560, group: "Breakfast"),
            ChainFood(name: "Hash Browns (6 pieces)", kcal: 130, fat: 8, carbs: 14, protein: 1, sugar: 0, sodium: 300, group: "Breakfast"),
            ChainFood(name: "Avocado Toast", kcal: 240, fat: 11, carbs: 29, protein: 6, sugar: 2, sodium: 530, group: "Breakfast"),
            ChainFood(name: "Snackin' Bacon (8 pieces)", kcal: 190, fat: 12, carbs: 11, protein: 10, sugar: 9, sodium: 520, group: "Breakfast"),
        ],
        note: nil)

    static let dutchBros = CoffeeChain(
        id: "dutchbros", name: "Dutch Bros",
        sizes: threeSizes([12, 16, 20], [16, 24, 32], shots: [2, 2, 3], icedShots: [2, 3, 4], pumps: [2, 3, 4], icedPumps: [3, 4, 5]),
        defaultMilk: .twoPercent,
        syrupPump: Nutrients(kcal: 25, carbs: 6, sugar: 6),
        whip: Nutrients(kcal: 70, fat: 6, carbs: 4, protein: 0.5, sugar: 4, sodium: 10),
        menu: [
            DrinkRecipe(id: "db-911", name: "9-1-1", base: .breve, flavors: [.irishCream], milk: .halfAndHalf, group: "Dutch Classics", aliases: ["911", "nine one one"]),
            DrinkRecipe(id: "db-annihilator", name: "Annihilator", base: .breve, flavors: [.chocolateMacadamia], milk: .halfAndHalf, group: "Dutch Classics"),
            DrinkRecipe(id: "db-golden-eagle", name: "Golden Eagle", base: .breve, flavors: [.vanilla, .caramelSauce], flavorShare: [0.5, 0.5], whip: true, drizzle: true, milk: .halfAndHalf, group: "Dutch Classics"),
            DrinkRecipe(id: "db-kicker", name: "Kicker", base: .breve, flavors: [.irishCream], milk: .halfAndHalf, group: "Dutch Classics"),
            DrinkRecipe(id: "db-caramelizer", name: "Caramelizer", base: .latte, flavors: [.mocha, .caramelSauce], flavorShare: [0.5, 0.5], group: "Dutch Classics"),
            DrinkRecipe(id: "db-cocomo", name: "Cocomo", base: .latte, flavors: [.mocha, .coconut], flavorShare: [0.5, 0.5], group: "Dutch Classics"),
            DrinkRecipe(id: "db-double-torture", name: "Double Torture", base: .latte, flavors: [.mocha, .hazelnut], flavorShare: [0.5, 0.5], group: "Dutch Classics"),
            DrinkRecipe(id: "db-white-mocha", name: "White Chocolate Mocha", base: .latte, flavors: [.whiteMocha], group: "Dutch Classics"),
            DrinkRecipe(id: "db-double-chocolate", name: "Double Chocolate Mocha", base: .latte, flavors: [.mocha, .darkChocolate], flavorShare: [0.5, 0.5], group: "Dutch Classics"),
            DrinkRecipe(id: "db-latte", name: "Latte", base: .latte, group: "Coffee Classics"),
            DrinkRecipe(id: "db-breve", name: "Breve", base: .breve, milk: .halfAndHalf, group: "Coffee Classics"),
            DrinkRecipe(id: "db-mocha", name: "Mocha", base: .latte, flavors: [.mocha], group: "Coffee Classics"),
            DrinkRecipe(id: "db-americano", name: "Americano", base: .americano, group: "Coffee Classics"),
            DrinkRecipe(id: "db-cold-brew", name: "Cold Brew", base: .coldBrew, hot: false, group: "Coffee Classics"),
            DrinkRecipe(id: "db-nitro", name: "Nitro Cold Brew", base: .nitro, hot: false, group: "Coffee Classics"),
            DrinkRecipe(id: "db-chai", name: "Chai", base: .chai, group: "Tea"),
            DrinkRecipe(id: "db-rebel", name: "Rebel (Original)", base: .energy, flavors: [.raspberry], hot: false, group: "Rebel energy", aliases: ["rebel", "energy"]),
            DrinkRecipe(id: "db-electric-berry", name: "Electric Berry Rebel", base: .energy, flavors: [.raspberry], hot: false, group: "Rebel energy"),
            DrinkRecipe(id: "db-sugar-free-rebel", name: "Sugar-Free Rebel", base: .energy, flavors: [.sugarFree], hot: false, group: "Rebel energy"),
            DrinkRecipe(id: "db-lemonade", name: "Lemonade", base: .refresher, hot: false, group: "Other drinks"),
            DrinkRecipe(id: "db-golden-eagle-freeze", name: "Golden Eagle Freeze", base: .blended, flavors: [.vanilla, .caramelSauce], flavorShare: [0.5, 0.5], whip: true, hot: false, milk: .halfAndHalf, group: "Freeze", aliases: ["freeze", "blended"]),
            DrinkRecipe(id: "db-mocha-freeze", name: "Mocha Freeze", base: .blended, flavors: [.mocha], whip: true, hot: false, milk: .halfAndHalf, group: "Freeze"),
        ],
        food: [
            ChainFood(name: "Blueberry Muffin Top", kcal: 340, fat: 14, carbs: 50, protein: 4, sugar: 28, sodium: 300, group: "Snacks"),
            ChainFood(name: "Chocolate Chip Muffin Top", kcal: 370, fat: 17, carbs: 52, protein: 5, sugar: 31, sodium: 310, group: "Snacks"),
            ChainFood(name: "Granola Bar", kcal: 200, fat: 8, carbs: 29, protein: 4, sugar: 12, sodium: 120, group: "Snacks"),
        ],
        note: "Breves use half & half. Dutch Bros food numbers are rough estimates.", icedMilkFactor: 0.42)

    // Other chains: standard drinks plus a few signatures. Food comes from search or Describe it.
    static let timHortons = CoffeeChain(id: "timhortons", name: "Tim Hortons",
        sizes: threeSizes([10, 14, 20], [16, 24, 32], pumps: [1, 2, 3]), defaultMilk: .twoPercent,
        syrupPump: Nutrients(kcal: 25, carbs: 6, sugar: 6), whip: Nutrients(kcal: 60, fat: 5, carbs: 3, sugar: 3),
        menu: classics(prefix: "th") + [
            DrinkRecipe(id: "th-double-double", name: "Double-Double", base: .brewed, iced: false, milk: .none, group: "Coffee", aliases: ["double double"]),
            DrinkRecipe(id: "th-french-vanilla", name: "French Vanilla", base: .hotChocolate, flavors: [.vanilla], iced: false, milk: .whole, group: "Other drinks"),
            DrinkRecipe(id: "th-iced-capp", name: "Iced Capp", base: .blended, flavors: [.classic], hot: false, milk: .halfAndHalf, group: "Frozen", aliases: ["ice capp"]),
        ], food: [], note: "A Double-Double is brewed coffee with 2 creams and 2 sugars: add them in the builder.")
    static let peets = chainWithClassics(id: "peets", name: "Peet's Coffee", prefix: "pe", extra: [
        DrinkRecipe(id: "pe-havana", name: "Havana Cappuccino", base: .cappuccino, flavors: [.brownSugar], flavorShare: [0.5]),
        DrinkRecipe(id: "pe-caramel-pecan", name: "Caramel Pecan Latte", base: .latte, flavors: [.caramel, .toffeeNut], flavorShare: [0.5, 0.5]),
    ])
    static let caribou = chainWithClassics(id: "caribou", name: "Caribou Coffee", prefix: "cb", extra: [
        DrinkRecipe(id: "cb-turtle", name: "Turtle Mocha", base: .latte, flavors: [.mocha, .caramelSauce], flavorShare: [0.5, 0.5], whip: true),
        DrinkRecipe(id: "cb-caramel-high-rise", name: "Caramel High Rise", base: .latte, flavors: [.caramelSauce, .whiteMocha], flavorShare: [0.5, 0.5], whip: true),
        DrinkRecipe(id: "cb-mint-condition", name: "Mint Condition", base: .latte, flavors: [.darkChocolate, .peppermint], flavorShare: [0.5, 0.5], whip: true),
    ])
    static let scooters = chainWithClassics(id: "scooters", name: "Scooter's Coffee", prefix: "sc", extra: [
        DrinkRecipe(id: "sc-caramelicious", name: "Caramelicious", base: .latte, flavors: [.caramelSauce], whip: true, drizzle: true, aliases: ["caramelicious"]),
    ])
    static let ziggis = chainWithClassics(id: "ziggis", name: "Ziggi's Coffee", prefix: "zg", extra: [
        DrinkRecipe(id: "zg-snickerdoodle", name: "Snickerdoodle Latte", base: .latte, flavors: [.cinnamonDolce, .whiteMocha], flavorShare: [0.5, 0.5]),
        DrinkRecipe(id: "zg-zingers", name: "Zingers Energy", base: .energy, flavors: [.raspberry], hot: false, group: "Energy", aliases: ["energy"]),
    ])
    static let humanBean = chainWithClassics(id: "humanbean", name: "The Human Bean", prefix: "hb", extra: [
        DrinkRecipe(id: "hb-caramel-breve", name: "Caramel Breve", base: .breve, flavors: [.caramelSauce], milk: .halfAndHalf),
        DrinkRecipe(id: "hb-coconut-mocha", name: "Coconut Mocha", base: .latte, flavors: [.mocha, .coconut], flavorShare: [0.5, 0.5]),
    ])
    static let biggby = chainWithClassics(id: "biggby", name: "Biggby Coffee", prefix: "bg", extra: [
        DrinkRecipe(id: "bg-teddy-bear", name: "Teddy Bear Latte", base: .latte, flavors: [.whiteMocha, .vanilla], flavorShare: [0.5, 0.5]),
        DrinkRecipe(id: "bg-caramel-marvel", name: "Caramel Marvel", base: .latte, flavors: [.caramelSauce], whip: true),
    ])
    static let blackRifle = chainWithClassics(id: "blackrifle", name: "Black Rifle Coffee", prefix: "br", extra: [])
    static let mccafe = CoffeeChain(id: "mccafe", name: "McCafé (McDonald's)",
        sizes: threeSizes([12, 16, 21], [16, 21, 32], shots: [1, 2, 2], pumps: [2, 3, 4]), defaultMilk: .whole,
        syrupPump: Nutrients(kcal: 25, carbs: 6, sugar: 6), whip: Nutrients(kcal: 60, fat: 5, carbs: 3, sugar: 3),
        menu: classics(prefix: "mc") + [
            DrinkRecipe(id: "mc-frappe-caramel", name: "Caramel Frappé", base: .blended, flavors: [.caramel], whip: true, drizzle: true, hot: false, milk: .whole, group: "Frozen", aliases: ["frappe"]),
        ], food: [], note: "McDonald's food is in the regular food search.")

    /// Any coffee shop without a menu here: standard drinks in small, medium and large.
    static let generic = CoffeeChain(id: "local", name: "Local coffee shop",
        sizes: threeSizes([12, 16, 20], [16, 20, 24], shots: [1, 2, 2], icedShots: [2, 2, 3], pumps: [2, 3, 4]),
        defaultMilk: .whole, syrupPump: Nutrients(kcal: 20, carbs: 5, sugar: 5),
        whip: Nutrients(kcal: 70, fat: 7, carbs: 2, protein: 0.5, sugar: 2),
        menu: classics(prefix: "local"), food: [],
        note: "For any shop not listed. Pick the closest drink and size, then match the milk and pumps.")

    static func chainWithClassics(id: String, name: String, prefix: String, extra: [DrinkRecipe]) -> CoffeeChain {
        CoffeeChain(id: id, name: name,
                    sizes: threeSizes([12, 16, 20], [16, 24, 32], shots: [1, 2, 2], icedShots: [2, 2, 3], pumps: [2, 3, 4]),
                    defaultMilk: .twoPercent, syrupPump: Nutrients(kcal: 25, carbs: 6, sugar: 6),
                    whip: Nutrients(kcal: 70, fat: 7, carbs: 2, protein: 0.5, sugar: 2),
                    menu: classics(prefix: prefix) + extra.map { r in var r = r; if r.group == "Espresso drinks" { r.group = "Signature drinks" }; return r },
                    food: [], note: nil)
    }
}
