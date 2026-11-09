import SwiftData
import SwiftUI

/// Searchable, filterable list of exercises. Shared by the picker and the library.
struct ExerciseBrowser<Accessory: View>: View {
    @Binding var search: String
    @Query(sort: \CustomExercise.name) private var custom: [CustomExercise]
    @Query(sort: \WorkoutExercise.order) private var used: [WorkoutExercise]
    @State private var muscle: String?
    @State private var equipment: String?
    var accessory: (ExerciseInfo) -> Accessory
    var tap: (ExerciseInfo) -> Void

    private var all: [ExerciseInfo] { custom.map(ExerciseInfo.custom) + ExerciseLibrary.shared.all }

    private var filtered: [ExerciseInfo] {
        let tokens = search.lowercased().split(separator: " ")
        return all.filter { e in
            (muscle == nil || e.primary.contains(muscle!) ) &&
            (equipment == nil || e.equipment == equipment) &&
            tokens.allSatisfy { e.name.lowercased().contains($0) }
        }
    }

    /// Exercises she's done before float to the top when not searching.
    private var recentIDs: [String] {
        var seen = Set<String>(), out: [String] = []
        for we in used.sorted(by: { ($0.workout?.startedAt ?? .distantPast) > ($1.workout?.startedAt ?? .distantPast) }) {
            if seen.insert(we.exerciseID).inserted { out.append(we.exerciseID) }
            if out.count == 8 { break }
        }
        return out
    }

    var body: some View {
        List {
            Section {
                filters
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            if search.isEmpty && muscle == nil && equipment == nil {
                let recent = recentIDs.compactMap { id in all.first { $0.id == id } }
                if !recent.isEmpty {
                    Section("Recent") { ForEach(recent) { row($0) } }
                }
            }
            Section(filtered.isEmpty ? "No matches" : "\(filtered.count) exercises") {
                ForEach(filtered) { row($0) }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button("Any muscle") { muscle = nil }
                    ForEach(ExerciseLibrary.muscleGroups, id: \.self) { m in Button(m.capitalized) { muscle = m } }
                } label: { filterLabel(muscle?.capitalized ?? "Muscle", active: muscle != nil) }
                Menu {
                    Button("Any equipment") { equipment = nil }
                    ForEach(ExerciseLibrary.equipmentTypes, id: \.self) { e in Button(e.capitalized) { equipment = e } }
                } label: { filterLabel(equipment?.capitalized ?? "Equipment", active: equipment != nil) }
                if muscle != nil || equipment != nil {
                    Button("Clear") { muscle = nil; equipment = nil }.font(.subheadline)
                }
            }
            .padding(.horizontal, 4)
        }
    }

    private func filterLabel(_ text: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.caption2.weight(.bold))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(active ? Color.white : Color.primary)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(active ? Color.accentColor : Color.card, in: Capsule())
    }

    private func row(_ e: ExerciseInfo) -> some View {
        Button { tap(e) } label: {
            HStack(spacing: 12) {
                ExerciseThumb(exercise: e, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                    Text("\(e.primaryMuscle) · \(e.equipmentLabel)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                accessory(e)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.card)
    }
}

/// Pick one or more exercises to add to a routine or workout.
struct ExercisePickerView: View {
    var onDone: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var selected: [String] = []
    @State private var info: ExerciseInfo?
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            ExerciseBrowser(search: $search, accessory: { e in
                HStack(spacing: 6) {
                    Button { info = e } label: {
                        Image(systemName: "info.circle").font(.title3).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    Image(systemName: selected.contains(e.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(selected.contains(e.id) ? Color.accentColor : Color.secondary.opacity(0.5))
                }
            }, tap: { e in
                Haptics.tap()
                if let i = selected.firstIndex(of: e.id) { selected.remove(at: i) } else { selected.append(e.id) }
            })
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search exercises")
            .navigationTitle("Add exercises")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button("New", systemImage: "plus") { showCreate = true }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if !selected.isEmpty {
                    Button("Add \(selected.count) exercise\(selected.count == 1 ? "" : "s")") {
                        onDone(selected)
                        dismiss()
                    }
                    .buttonStyle(.primary)
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 8)
                }
            }
            .sheet(item: $info) { e in
                NavigationStack { ExerciseDetailView(exercise: e, metric: false, showsHistory: false) }
                    .presentationDetents([.large])
            }
            .sheet(isPresented: $showCreate) {
                CreateExerciseView { id in selected.append(id) }
            }
        }
    }
}

struct CreateExerciseView: View {
    var onCreated: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle = "chest"
    @State private var equipment = "dumbbell"

    var body: some View {
        NavigationStack {
            Form {
                TextField("Exercise name", text: $name)
                Picker("Main muscle", selection: $muscle) {
                    ForEach(ExerciseLibrary.muscleGroups, id: \.self) { Text($0.capitalized).tag($0) }
                }
                Picker("Equipment", selection: $equipment) {
                    ForEach(ExerciseLibrary.equipmentTypes, id: \.self) { Text($0.capitalized).tag($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("New exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let ex = CustomExercise(name: name.trimmingCharacters(in: .whitespaces), muscle: muscle, equipment: equipment)
                        context.insert(ex)
                        onCreated(ex.id)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Browse every exercise with its demo.
struct ExerciseLibraryView: View {
    @Bindable var profile: UserProfile
    @State private var search = ""
    @State private var selected: ExerciseInfo?

    var body: some View {
        ExerciseBrowser(search: $search, accessory: { _ in
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }, tap: { e in selected = e })
        .searchable(text: $search, prompt: "Search exercises")
        .navigationTitle("Exercises")
        .navigationDestination(item: $selected) { e in
            ExerciseDetailView(exercise: e, metric: profile.usesMetric, showsHistory: true)
        }
    }
}
