import SwiftData
import SwiftUI

/// Make a food from a nutrition label. Saved to "My Foods".
struct CreateFoodView: View {
    var initialName: String
    var barcode: String? = nil
    /// Starts from an existing food so she only fixes the numbers that are wrong.
    var prefill: FoodDraft? = nil
    var onCreated: (FoodDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var brand = ""
    @State private var servingLabel = "1 serving"
    @State private var servingGrams: Double = 0
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0
    @State private var fiber: Double = 0
    @State private var sugar: Double = 0
    @State private var sodium: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (e.g. Protein bar)", text: $name)
                    TextField("Brand (optional)", text: $brand)
                }
                Section {
                    TextField("Serving (e.g. 1 bar, 1 cup)", text: $servingLabel)
                    numberRow("Grams per serving", $servingGrams, "g (optional)")
                } header: {
                    Text("Serving size")
                } footer: {
                    Text("Adding the grams lets you log any amount later.")
                }
                Section("Per serving") {
                    numberRow("Calories", $kcal, "cal")
                    numberRow("Protein", $protein, "g")
                    numberRow("Carbs", $carbs, "g")
                    numberRow("Fat", $fat, "g")
                }
                Section("More (optional)") {
                    numberRow("Fiber", $fiber, "g")
                    numberRow("Sugar", $sugar, "g")
                    numberRow("Sodium", $sodium, "mg")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(prefill == nil ? "New food" : "Fix the numbers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.semibold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || kcal <= 0)
                }
            }
            .onAppear {
                if let f = prefill, name.isEmpty {
                    name = f.name; brand = f.brand.replacingOccurrences(of: #" · \d{4} menu$"#, with: "", options: .regularExpression)
                    servingLabel = f.baseLabel; servingGrams = f.baseGrams ?? 0
                    kcal = f.kcal.rounded(); protein = f.protein; carbs = f.carbs; fat = f.fat
                    fiber = f.fiber; sugar = f.sugar; sodium = f.sodiumMg
                }
                if name.isEmpty { name = initialName.capitalized }
            }
        }
    }

    private func numberRow(_ label: String, _ value: Binding<Double>, _ unit: String) -> some View {
        HStack {
            Text(label)
            Spacer()
            DecimalField(placeholder: "0", value: value, suffix: unit)
                .frame(maxWidth: 170)
        }
    }

    private func save() {
        let key = barcode.map { "barcode-\($0)" } ?? "custom-\(UUID().uuidString)"
        let label = servingLabel.trimmingCharacters(in: .whitespaces).isEmpty ? "1 serving" : servingLabel
        let draft = FoodDraft(key: key, name: name.trimmingCharacters(in: .whitespaces), brand: brand,
                              source: .custom, barcode: barcode, baseLabel: label,
                              baseGrams: servingGrams > 0 ? servingGrams : nil,
                              kcal: kcal, protein: protein, carbs: carbs, fat: fat,
                              fiber: fiber, sugar: sugar, sodiumMg: sodium)
        draft.upsert(in: context)
        Haptics.success()
        onCreated(draft)
    }
}

/// Log calories (and optionally macros) without picking a food.
struct QuickAddView: View {
    let meal: Meal
    let day: Date
    var onLogged: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name = ""
    @State private var kcal: Double = 0
    @State private var protein: Double = 0
    @State private var carbs: Double = 0
    @State private var fat: Double = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Calories").font(.headline)
                        Spacer()
                        DecimalField(placeholder: "0", value: $kcal, suffix: "cal", font: .number(22, weight: .semibold))
                    }
                    TextField("Label (optional)", text: $name)
                }
                Section("Macros (optional)") {
                    row("Protein", $protein)
                    row("Carbs", $carbs)
                    row("Fat", $fat)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Quick add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let draft = FoodDraft(key: "", name: name.isEmpty ? "Quick add" : name, source: .quick,
                                              baseLabel: "", baseGrams: nil, kcal: kcal,
                                              protein: protein, carbs: carbs, fat: fat)
                        FoodLog.log(draft, multiplier: 1, amountLabel: "", meal: meal, day: day, in: context)
                        Haptics.success()
                        onLogged()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(kcal <= 0)
                }
            }
        }
    }

    private func row(_ label: String, _ value: Binding<Double>) -> some View {
        HStack {
            Text(label)
            Spacer()
            DecimalField(placeholder: "0", value: value, suffix: "g").frame(maxWidth: 140)
        }
    }
}
