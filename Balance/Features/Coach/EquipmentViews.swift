import SwiftData
import SwiftUI

/// Workout locations and their equipment. Changing them updates the plan.
struct EquipmentListView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \EquipmentProfile.createdAt) private var profiles: [EquipmentProfile]
    @State private var editing: EquipmentProfile?

    var body: some View {
        List {
            Section {
                ForEach(profiles) { p in
                    Button { editing = p } label: {
                        HStack(spacing: 12) {
                            Image(systemName: p.place.symbol)
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 36, height: 36)
                                .background(Color.accentColor.opacity(0.12), in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).font(.headline).foregroundStyle(.primary)
                                Text(p.equipment.isEmpty ? "Bodyweight only" : "\(p.equipment.count) items")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if p.isActive {
                                Text("In use").font(.caption.weight(.semibold)).foregroundStyle(Color.positive)
                            }
                        }
                    }
                    .listRowBackground(Color.card)
                    .swipeActions {
                        if profiles.count > 1 {
                            Button("Delete", role: .destructive) { context.delete(p) }
                        }
                    }
                }
                Button {
                    let p = EquipmentProfile(name: "New place", place: WorkoutPlace.home.rawValue, equipment: [], isActive: profiles.isEmpty)
                    context.insert(p)
                    editing = p
                } label: { Label("Add a place", systemImage: "plus.circle.fill") }
                .listRowBackground(Color.card)
            } footer: {
                Text("Your workouts use the equipment at the place marked “In use”. Switch places from the Train tab before a workout.")
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Equipment")
        .sheet(item: $editing) { p in
            NavigationStack { EquipmentEditor(equipmentProfile: p, profile: profile) }
        }
    }
}

struct EquipmentEditor: View {
    @Bindable var equipmentProfile: EquipmentProfile
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<String> = []
    @State private var before: Set<String> = []
    @State private var result: EquipmentChangeResult?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                TextField("Name", text: $equipmentProfile.name).font(.title3.weight(.semibold)).card()
                PickerCard(title: "Type of place", options: WorkoutPlace.allCases.filter { $0 != .both }, label: \.label,
                           selection: Binding(get: { equipmentProfile.place }, set: { equipmentProfile.placeRaw = $0.rawValue }))
                HStack {
                    Text("Equipment").font(.headline)
                    Spacer()
                    Button("Full gym") { selection = Set(EquipmentKind.fullGym.map(\.rawValue)) }.font(.subheadline)
                    Button("Clear") { selection = [] }.font(.subheadline)
                }
                EquipmentPicker(selection: $selection)
                if selection.contains(EquipmentKind.dumbbells.rawValue) || selection.contains(EquipmentKind.adjustableDumbbells.rawValue) {
                    WeightInput(label: "Lightest dumbbell", kg: $equipmentProfile.dumbbellMinKg, metric: profile.usesMetric).card()
                    WeightInput(label: "Heaviest dumbbell", kg: $equipmentProfile.dumbbellMaxKg, metric: profile.usesMetric).card()
                }
                if !equipmentProfile.isActive {
                    Button("Use this place for workouts") { equipmentProfile.activate(in: context) }.buttonStyle(.soft)
                }
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationTitle("Equipment")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }.fontWeight(.semibold)
            }
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
        }
        .onAppear {
            selection = Set(equipmentProfile.equipment)
            before = equipmentProfile.available
        }
        .sheet(item: $result, onDismiss: { dismiss() }) { r in
            NavigationStack { EquipmentChangeView(result: r, profile: profile) }
                .presentationDetents([.medium, .large])
        }
    }

    private func save() {
        equipmentProfile.equipment = Array(selection).sorted()
        try? context.save()
        guard equipmentProfile.isActive, var plan = Coach.plan(in: context) else { dismiss(); return }
        let input = Coach.input(profile: profile, context: context)
        let swaps = ProgramEngine.adapt(&plan, input: input)
        let upgrades = ProgramEngine.upgrades(plan, input: input, previous: before)
        Coach.save(plan, in: context)
        if swaps.isEmpty && upgrades.isEmpty { dismiss() } else { result = EquipmentChangeResult(swaps: swaps, upgrades: upgrades) }
    }
}

struct EquipmentChangeResult: Identifiable {
    let id = UUID()
    let swaps: [ProgramEngine.Swap]
    let upgrades: [ProgramEngine.Swap]
}

struct EquipmentChangeView: View {
    let result: EquipmentChangeResult
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var applied: Set<String> = []

    var body: some View {
        List {
            if !result.swaps.isEmpty {
                Section {
                    ForEach(result.swaps) { s in swapRow(s) }
                } header: { Text("Swapped automatically") } footer: {
                    Text("These needed equipment you no longer have. The rest of your plan and progress stay the same.")
                }
            }
            if !result.upgrades.isEmpty {
                Section {
                    ForEach(result.upgrades) { s in
                        HStack {
                            swapRow(s)
                            Spacer()
                            if applied.contains(s.id) {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.positive)
                            } else {
                                Button("Use") {
                                    guard var plan = Coach.plan(in: context) else { return }
                                    ProgramEngine.apply(s, to: &plan, input: Coach.input(profile: profile, context: context))
                                    Coach.save(plan, in: context)
                                    applied.insert(s.id)
                                }
                                .buttonStyle(.soft)
                            }
                        }
                    }
                } header: { Text("New options") } footer: {
                    Text("Your new equipment opens up these alternatives. Use them if you like.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Plan updated")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
    }

    private func swapRow(_ s: ProgramEngine.Swap) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(s.to).font(.subheadline.weight(.semibold))
            Text("instead of \(s.from)").font(.caption).foregroundStyle(.secondary)
        }
        .listRowBackground(Color.card)
    }
}

/// Small menu to switch which place's equipment workouts use.
struct PlaceSwitcher: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Query(sort: \EquipmentProfile.createdAt) private var profiles: [EquipmentProfile]
    @State private var result: EquipmentChangeResult?

    var body: some View {
        if profiles.count > 1 {
            Menu {
                ForEach(profiles) { p in
                    Button { switchTo(p) } label: {
                        if p.isActive { Label(p.name, systemImage: "checkmark") } else { Text(p.name) }
                    }
                }
            } label: {
                Label(profiles.first(where: \.isActive)?.name ?? "Place", systemImage: "mappin.and.ellipse")
                    .font(.subheadline.weight(.semibold))
            }
            .sheet(item: $result) { r in
                NavigationStack { EquipmentChangeView(result: r, profile: profile) }.presentationDetents([.medium, .large])
            }
        }
    }

    private func switchTo(_ p: EquipmentProfile) {
        guard !p.isActive else { return }
        let before = EquipmentProfile.active(in: context)?.available ?? []
        p.activate(in: context)
        guard var plan = Coach.plan(in: context) else { return }
        let input = Coach.input(profile: profile, context: context)
        let swaps = ProgramEngine.adapt(&plan, input: input)
        let upgrades = ProgramEngine.upgrades(plan, input: input, previous: before)
        plan.equipmentProfileID = p.id
        Coach.save(plan, in: context)
        Haptics.success()
        if !swaps.isEmpty || !upgrades.isEmpty { result = EquipmentChangeResult(swaps: swaps, upgrades: upgrades) }
    }
}
