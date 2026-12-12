import SwiftData
import SwiftUI

/// Searchable, filterable list of exercises. Shared by the picker and the library.
/// Opens on her recent and favorite exercises; the full list is one tap away.
struct ExerciseBrowser<Accessory: View>: View {
    @Binding var search: String
    @Query(sort: \CustomExercise.name) private var custom: [CustomExercise]
    @Query(sort: \WorkoutExercise.order) private var used: [WorkoutExercise]
    @Query(sort: \EquipmentProfile.createdAt) private var places: [EquipmentProfile]
    @AppStorage("favoriteExercises") private var favoritesRaw = ""
    @AppStorage("exerciseMyEquipmentOnly") private var myEquipmentOnly = true
    @State private var muscle: String?
    @State private var equipment: String?
    @State private var kind: Kind?
    @State private var showAll = false
    var accessory: (ExerciseInfo) -> Accessory
    var tap: (ExerciseInfo) -> Void

    enum Kind: String, CaseIterable {
        case strength = "Strength", cardio = "Cardio", stretch = "Stretch", sports = "Sports"
        func matches(_ e: ExerciseInfo) -> Bool {
            switch self {
            case .strength: return ["strength", "powerlifting", "olympic weightlifting", "plyometrics"].contains(e.category)
            case .cardio: return e.category == "cardio"
            case .stretch: return e.category == "stretching"
            case .sports: return e.category == "sports"
            }
        }
    }

    private var all: [ExerciseInfo] { custom.map(ExerciseInfo.custom) + ExerciseLibrary.shared.all }
    private var favorites: [String] { favoritesRaw.split(separator: ",").map(String.init) }
    private var owned: Set<String>? {
        guard let p = places.first(where: \.isActive) ?? places.first else { return nil }
        return p.available
    }
    private var browsing: Bool { !search.isEmpty || muscle != nil || equipment != nil || kind != nil || showAll }

    private var filtered: [ExerciseInfo] {
        let tokens = search.lowercased().split(separator: " ")
        return all.filter { e in
            (muscle == nil || e.primary.contains(muscle!)) &&
            (equipment == nil || e.equipment == equipment) &&
            (kind == nil || kind!.matches(e)) &&
            (!myEquipmentOnly || fits(e)) &&
            tokens.allSatisfy { e.name.lowercased().contains($0) }
        }
    }

    /// Whether she has what this exercise needs at the place she's using.
    private func fits(_ e: ExerciseInfo) -> Bool {
        guard let owned else { return true }
        func has(_ k: EquipmentKind...) -> Bool { k.contains { owned.contains($0.rawValue) } }
        if e.isCustom { return true }
        switch e.id {
        case "running-treadmill", "jogging-treadmill", "walking-treadmill": return has(.treadmill, .walkingPad)
        case "bicycling-stationary", "recumbent-bike": return has(.exerciseBike)
        case "elliptical-trainer": return has(.elliptical)
        case "rowing-stationary": return has(.rower)
        case "stairmaster", "step-mill": return has(.stairClimber)
        default: break
        }
        switch e.equipment {
        case "body only", "other", "foam roll": return true
        case "barbell", "e-z curl bar": return has(.barbell)
        case "dumbbell": return has(.dumbbells)
        case "kettlebells": return has(.kettlebells)
        case "bands": return has(.bands)
        case "cable": return has(.cableMachine)
        case "exercise ball": return has(.stabilityBall)
        case "machine": return !owned.isDisjoint(with: EquipmentKind.allCases.filter { $0.group == .machines }.map(\.rawValue))
        default: return false
        }
    }

    /// Exercises she's done before, newest first.
    private var recentIDs: [String] {
        var seen = Set<String>(), out: [String] = []
        for we in used.sorted(by: { ($0.workout?.startedAt ?? .distantPast) > ($1.workout?.startedAt ?? .distantPast) }) {
            if seen.insert(we.exerciseID).inserted { out.append(we.exerciseID) }
            if out.count == 10 { break }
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
            if browsing {
                Section(filtered.isEmpty ? "No matches" : "\(filtered.count) exercises") {
                    ForEach(filtered) { row($0) }
                    if filtered.isEmpty && myEquipmentOnly {
                        Button("Show exercises for all equipment") { myEquipmentOnly = false }
                            .listRowBackground(Color.card)
                    }
                }
            } else {
                let favs = favorites.compactMap { id in all.first { $0.id == id } }
                if !favs.isEmpty {
                    Section("Favorites") { ForEach(favs) { row($0) } }
                }
                let recent = recentIDs.filter { !favorites.contains($0) }.compactMap { id in all.first { $0.id == id } }
                if !recent.isEmpty {
                    Section("Recent") { ForEach(recent) { row($0) } }
                }
                Section {
                    Button { showAll = true } label: {
                        Label("Browse all \(filtered.count) exercises", systemImage: "list.bullet")
                    }
                    .listRowBackground(Color.card)
                } footer: {
                    if favs.isEmpty && recent.isEmpty {
                        Text("Search above or pick a type. Press and hold any exercise to add it to your favorites.")
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .screenBackground()
    }

    private var filters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Kind.allCases, id: \.self) { k in
                        Button { Haptics.tap(); kind = kind == k ? nil : k } label: { filterLabel(k.rawValue, active: kind == k, chevron: false) }
                            .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 4)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button { Haptics.tap(); myEquipmentOnly.toggle() } label: {
                        filterLabel("My equipment only", active: myEquipmentOnly, chevron: false)
                    }
                    .buttonStyle(.plain)
                    Menu {
                        Button("Any muscle") { muscle = nil }
                        ForEach(ExerciseLibrary.muscleGroups, id: \.self) { m in Button(m.capitalized) { muscle = m } }
                    } label: { filterLabel(muscle?.capitalized ?? "Muscle", active: muscle != nil) }
                    Menu {
                        Button("Any equipment") { equipment = nil }
                        ForEach(ExerciseLibrary.equipmentTypes, id: \.self) { e in Button(e.capitalized) { equipment = e } }
                    } label: { filterLabel(equipment?.capitalized ?? "Equipment", active: equipment != nil) }
                    if muscle != nil || equipment != nil || kind != nil || showAll {
                        Button("Clear") { muscle = nil; equipment = nil; kind = nil; showAll = false }.font(.subheadline)
                    }
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func filterLabel(_ text: String, active: Bool, chevron: Bool = true) -> some View {
        HStack(spacing: 4) {
            if !chevron && active { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            Text(text)
            if chevron { Image(systemName: "chevron.down").font(.caption2.weight(.bold)) }
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(active ? Color.white : Color.primary)
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(active ? Color.brand : Color.card, in: Capsule())
    }

    private func toggleFavorite(_ e: ExerciseInfo) {
        var list = favorites
        if let i = list.firstIndex(of: e.id) { list.remove(at: i) } else { list.insert(e.id, at: 0) }
        favoritesRaw = list.joined(separator: ",")
        Haptics.tap()
    }

    private func row(_ e: ExerciseInfo) -> some View {
        Button { tap(e) } label: {
            HStack(spacing: 12) {
                ExerciseThumb(exercise: e, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(e.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary).lineLimit(2)
                        if favorites.contains(e.id) { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.orange) }
                    }
                    Text(ActivityCatalog.isTimeBased(e) ? "\(e.category.capitalized) · time\(ActivityCatalog.tracksDistance(e.id) ? " and distance" : "")"
                         : "\(e.primaryMuscle) · \(e.equipmentLabel)\(e.needsPartner ? " · Needs a partner" : "")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                accessory(e)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.card)
        .contextMenu {
            Button(favorites.contains(e.id) ? "Remove from favorites" : "Add to favorites",
                   systemImage: favorites.contains(e.id) ? "star.slash" : "star") { toggleFavorite(e) }
        }
        .swipeActions(edge: .leading) {
            Button(favorites.contains(e.id) ? "Unstar" : "Star") { toggleFavorite(e) }.tint(.orange)
        }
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
                        .foregroundStyle(selected.contains(e.id) ? Color.brand : Color.secondary.opacity(0.5))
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
                if selected.isEmpty && !search.isEmpty {
                    Button { showCreate = true } label: {
                        Label("Can't find “\(search)”? Create it", systemImage: "plus.circle").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 8)
                }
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
                CreateExerciseView(initialName: search) { id in selected.append(id) }
            }
        }
    }
}

struct CreateExerciseView: View {
    var initialName = ""
    var onCreated: (String) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var muscle = "glutes"
    @State private var equipment = "body only"
    @State private var notes = ""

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
                Section {
                    TextField("How to do it, one step per line (optional)", text: $notes, axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Your own exercises are marked as yours, separate from Balance's reviewed library.")
                }
            }
            .onAppear { if name.isEmpty { name = initialName.capitalized } }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("New exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let ex = CustomExercise(name: name.trimmingCharacters(in: .whitespaces), muscle: muscle, equipment: equipment)
                        ex.notes = notes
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
