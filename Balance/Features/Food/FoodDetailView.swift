import SwiftData
import SwiftUI

/// Pick a serving and log a food. Also used to edit something already logged.
struct FoodDetailView: View {
    let food: FoodDraft
    @State var meal: Meal
    let day: Date
    var entry: FoodEntry? = nil
    var initialMultiplier: Double = 1
    var onLogged: () -> Void = {}
    /// Lets the screen swap in corrected numbers after a label scan.
    var onReplace: ((FoodDraft) -> Void)? = nil

    @Environment(\.modelContext) private var context
    @State private var showLabelScan = false
    @State private var showTypeIn = false
    @Environment(\.dismiss) private var dismiss
    @State private var option: ServingOption
    @State private var amount: Double

    init(food: FoodDraft, meal: Meal, day: Date, entry: FoodEntry? = nil, initialMultiplier: Double = 1,
         onReplace: ((FoodDraft) -> Void)? = nil, onLogged: @escaping () -> Void = {}) {
        self.food = food
        self.onReplace = onReplace
        self.day = day
        self.entry = entry
        self.initialMultiplier = initialMultiplier
        self.onLogged = onLogged
        _meal = State(initialValue: meal)
        let base = food.servingOptions[0]
        _option = State(initialValue: base)
        _amount = State(initialValue: initialMultiplier)
    }

    private var multiplier: Double { amount * option.multiplierPerUnit }
    private var amountLabel: String {
        if option.isGrams { return "\(amount.clean) \(option.label == "grams" ? "g" : "oz")" }
        return amount == 1 ? option.label : "\(amount.clean) × \(option.label)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(food.name).font(.title2.weight(.semibold))
                    if !food.brand.isEmpty { Text(food.brand).foregroundStyle(.secondary) }
                }

                summary

                VStack(spacing: 0) {
                    HStack {
                        Text("Serving")
                        Spacer()
                        Menu {
                            ForEach(food.servingOptions) { o in
                                Button(o.label) { switchTo(o) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(option.label).lineLimit(1)
                                Image(systemName: "chevron.up.chevron.down").font(.caption)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                    Divider()
                    HStack {
                        Text(option.isGrams ? "Amount" : "Servings")
                        Spacer()
                        Button { amount = max(option.isGrams ? 1 : 0.25, amount - step) } label: {
                            Image(systemName: "minus").frame(width: 32, height: 32)
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.circle)
                        DecimalField(placeholder: "1", value: $amount, alignment: .center)
                            .frame(width: 70)
                        Button { amount += step } label: {
                            Image(systemName: "plus").frame(width: 32, height: 32)
                        }
                        .buttonStyle(.bordered).buttonBorderShape(.circle)
                    }
                    .padding(.vertical, 8)
                    Divider()
                    HStack {
                        Text("Meal")
                        Spacer()
                        Picker("Meal", selection: $meal) {
                            ForEach(Meal.allCases) { Text($0.label).tag($0) }
                        }
                        .labelsHidden()
                    }
                    .padding(.vertical, 6)
                }
                .card(padding: 14)

                details
            }
            .padding(Metrics.gutter)
            .padding(.bottom, 90)
        }
        .screenBackground()
        .safeAreaInset(edge: .bottom) {
            Button(entry == nil ? "Add to \(meal.label)" : "Save") { save() }
                .buttonStyle(.primary)
                .disabled(amount <= 0)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 8)
                .background(Color.canvas.opacity(0.95))
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let entry {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Delete", role: .destructive) {
                        FoodLog.delete(entry, in: context)
                        dismiss()
                    }
                    .tint(.red)
                }
            }
        }
    }

    private var step: Double {
        if option.label == "grams" { return 10 }
        if option.label == "ounces" { return 0.5 }
        return 0.5
    }

    private func switchTo(_ new: ServingOption) {
        // Keep the same total when switching serving types.
        let total = multiplier
        option = new
        let raw = total / new.multiplierPerUnit
        amount = new.isGrams ? raw.rounded() : (raw * 4).rounded() / 4
        if amount <= 0 { amount = 1 }
    }

    private var summary: some View {
        let kcal = food.kcal * multiplier
        let p = food.protein * multiplier, c = food.carbs * multiplier, f = food.fat * multiplier
        let energy = max(p * 4 + c * 4 + f * 9, 1)
        return HStack(spacing: 18) {
            ZStack {
                MacroDonut(protein: p * 4 / energy, carbs: c * 4 / energy, fat: f * 9 / energy)
                if !NoNumbers.isOn {
                    VStack(spacing: 0) {
                        Text(kcal.whole).font(.number(24, weight: .bold)).contentTransition(.numericText())
                        Text("cal").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(width: 104, height: 104)
            VStack(alignment: .leading, spacing: 10) {
                macroLine("Protein", p, .protein)
                macroLine("Carbs", c, .carbs)
                macroLine("Fat", f, .fat)
            }
        }
        .card(padding: 18)
        .animation(.smooth, value: multiplier)
    }

    private func macroLine(_ name: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(name).font(.subheadline).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text("\(grams.clean) g").font(.number(16, weight: .medium))
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Nutrition").font(.headline).padding(.bottom, 6)
            detailRow("Fiber", food.unknown.contains("fiber") ? nil : food.fiber * multiplier, "g")
            detailRow("Sugar", food.unknown.contains("sugar") ? nil : food.sugar * multiplier, "g")
            detailRow("Sodium", food.unknown.contains("sodium") ? nil : food.sodiumMg * multiplier, "mg")
            if !food.unknown.isEmpty {
                Text("— means the label didn't list it.").font(.caption2).foregroundStyle(.tertiary).padding(.top, 6)
            }
            if food.key.hasPrefix("upc-") {
                Text("Source: USDA Branded Foods (from the product's label, stored on your iPhone)").font(.caption2).foregroundStyle(.tertiary).padding(.top, 8)
            } else if food.key.hasPrefix("off-") {
                Text("Source: Open Food Facts (shared database stored on your iPhone; numbers can be wrong)").font(.caption2).foregroundStyle(.tertiary).padding(.top, 8)
            } else if food.key.hasPrefix("menu-") {
                Text("Source: MenuStat, NYC Health (restaurant's published nutrition for the year shown; recipes change)").font(.caption2).foregroundStyle(.tertiary).padding(.top, 8)
            } else if food.source == .usda {
                Text("Source: USDA FoodData Central").font(.caption2).foregroundStyle(.tertiary).padding(.top, 8)
            } else if food.source == .barcode {
                Text("Source: Open Food Facts (shared online database; numbers can be wrong)").font(.caption2).foregroundStyle(.tertiary).padding(.top, 8)
            }
            if onReplace != nil {
                Text("Numbers look off?").font(.subheadline.weight(.semibold)).padding(.top, 12)
                HStack(spacing: 10) {
                    if food.source != .usda || food.key.hasPrefix("menu-") {
                        Button { showLabelScan = true } label: {
                            Label("Scan the label", systemImage: "doc.text.viewfinder").font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.soft)
                    }
                    Button { showTypeIn = true } label: {
                        Label("Type in the numbers", systemImage: "square.and.pencil").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.soft)
                }
                Text("Use the label, or nutrition facts from the restaurant's website. Your version is saved to My Foods.")
                    .font(.caption).foregroundStyle(.secondary)
                    .sheet(isPresented: $showLabelScan) {
                        LabelScanView(prefill: food, barcode: food.barcode) { draft in
                            showLabelScan = false
                            onReplace?(draft)
                        }
                    }
                    .sheet(isPresented: $showTypeIn) {
                        CreateFoodView(initialName: food.name, barcode: food.barcode, prefill: food) { draft in
                            showTypeIn = false
                            onReplace?(draft)
                        }
                    }
            }
        }
        .card(padding: 14)
    }

    private func detailRow(_ name: String, _ value: Double?, _ unit: String) -> some View {
        HStack {
            Text(name).font(.subheadline)
            Spacer()
            Text(value.map { "\(unit == "mg" ? $0.whole : $0.clean) \(unit)" } ?? "—").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
        }
        .padding(.vertical, 7)
    }

    private func save() {
        if let entry {
            FoodLog.update(entry, food: food, multiplier: multiplier, amountLabel: amountLabel, meal: meal)
        } else {
            FoodLog.log(food, multiplier: multiplier, amountLabel: amountLabel, meal: meal, day: day, in: context)
        }
        Haptics.success()
        onLogged()
        dismiss()
    }
}

struct MacroDonut: View {
    var protein: Double
    var carbs: Double
    var fat: Double

    var body: some View {
        let total = protein + carbs + fat
        ZStack {
            Circle().stroke(Color.cardRaised, lineWidth: 10)
            if total > 0 {
                segment(from: 0, to: protein / total, color: .protein)
                segment(from: protein / total, to: (protein + carbs) / total, color: .carbs)
                segment(from: (protein + carbs) / total, to: 1, color: .fat)
            }
        }
    }

    private func segment(from: Double, to: Double, color: Color) -> some View {
        Circle()
            .trim(from: from, to: max(from, to - 0.008))
            .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .butt))
            .rotationEffect(.degrees(-90))
    }
}

/// Edit or remove something already logged.
struct EditEntryView: View {
    let entry: FoodEntry
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let found = FoodLog.draft(for: entry, in: context)
        FoodDetailView(food: found.0, meal: entry.meal, day: entry.day, entry: entry, initialMultiplier: found.1)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
    }
}
