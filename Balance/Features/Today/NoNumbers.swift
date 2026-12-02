import SwiftUI

/// No-numbers mode: portions with your hand instead of calories and grams, everywhere.
enum NoNumbers {
    static let key = "noNumbersMode"
    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }

    /// Hand portions: palm of protein (~25 g), cupped hand of carbs (~30 g), thumb of fat (~10 g), fist of veggies.
    struct Plate {
        var protein: Double, veggies: Double, carbs: Double, fats: Double
    }

    static func eaten(_ entries: [FoodEntry]) -> Plate {
        Plate(protein: entries.reduce(0) { $0 + $1.protein } / 25,
              veggies: entries.reduce(0) { $0 + $1.fiber } / 2.5,
              carbs: entries.reduce(0) { $0 + $1.carbs } / 30,
              fats: entries.reduce(0) { $0 + $1.fat } / 10)
    }

    static func target(_ t: DailyTargets) -> Plate {
        Plate(protein: (Double(t.proteinG) / 25).rounded(), veggies: 5,
              carbs: (Double(t.carbsG) / 30).rounded(), fats: (Double(t.fatG) / 10).rounded())
    }

    static let coachRule = "The user is in No-numbers mode: never mention calories, macro grams or numbers about food. Talk in hand portions instead: a palm of protein, a fist of veggies, a cupped hand of carbs, a thumb of fats."
}

/// Today's plate in hand portions.
struct PlateCard: View {
    let entries: [FoodEntry]
    let targets: DailyTargets

    var body: some View {
        let e = NoNumbers.eaten(entries), t = NoNumbers.target(targets)
        VStack(alignment: .leading, spacing: 12) {
            Text("Your plate today").font(.headline)
            HStack(spacing: 8) {
                cell("🥩", "Protein", e.protein, t.protein, "palm")
                cell("🥦", "Veggies", e.veggies, t.veggies, "fist")
                cell("🍚", "Carbs", e.carbs, t.carbs, "hand")
                cell("🥑", "Fats", e.fats, t.fats, "thumb")
            }
            Text("Portions use your own hand: palm, fist, cupped hand, thumb. No counting needed.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }

    private func cell(_ emoji: String, _ title: String, _ have: Double, _ goal: Double, _ unit: String) -> some View {
        let h = Int(have.rounded()), g = Int(max(goal, 1))
        return VStack(spacing: 4) {
            Text(emoji).font(.title2)
            Text(title).font(.caption.weight(.bold))
            Text("\(min(h, 99)) of \(g) \(unit)\(g == 1 ? "" : "s")").font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
