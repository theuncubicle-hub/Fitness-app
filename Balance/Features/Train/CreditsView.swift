import SwiftUI

/// Where the app's photos and data come from.
struct CreditsView: View {
    private struct Credit: Identifiable {
        var id: String { title }
        let title: String
        let detail: String
        let link: String
    }

    private let credits = [
        Credit(title: "Exercise photos and instructions", detail: "Free Exercise DB by Yuhonas and contributors. Public domain (Unlicense).",
               link: "https://github.com/yuhonas/free-exercise-db"),
        Credit(title: "Food nutrition data", detail: "USDA FoodData Central, including Branded Foods for barcodes. Public domain.",
               link: "https://fdc.nal.usda.gov"),
        Credit(title: "Grocery products and online barcode lookups", detail: "Open Food Facts contributors. Open Database License (ODbL). The combined food list is rebuilt from the original sources by the open build script in Balance's public code.",
               link: "https://world.openfoodfacts.org"),
        Credit(title: "Restaurant menu items", detail: "MenuStat, NYC Department of Health and Mental Hygiene, via NYC Open Data. Menus change, so each item shows the year it was recorded.",
               link: "https://data.cityofnewyork.us/d/qgc5-ecnb"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(credits) { c in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(c.title).font(.subheadline.weight(.semibold))
                        Text(c.detail).font(.caption).foregroundStyle(.secondary)
                        if let url = URL(string: c.link) {
                            Link(c.link.replacingOccurrences(of: "https://", with: ""), destination: url).font(.caption)
                        }
                    }
                    .padding(.vertical, 2)
                }
            } footer: {
                Text("Coaching tips, plans and recipes are written for Balance.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Breathing and safety in two short cards, for the exercise page during a workout.
struct ExerciseQuickSafety: View {
    let exercise: ExerciseInfo

    var body: some View {
        if let c = CoachLibrary.shared.exercise(exercise.id), !(c.breathing.isEmpty && c.safety.isEmpty) {
            VStack(alignment: .leading, spacing: 12) {
                if !c.breathing.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Breathing", systemImage: "wind").font(.headline)
                        Text(c.breathing).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
                if !c.safety.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Label("Safety", systemImage: "exclamationmark.shield").font(.headline)
                        Text(c.safety).font(.subheadline)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
            }
        }
    }
}
