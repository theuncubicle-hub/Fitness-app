import SwiftData
import SwiftUI

struct RoutineEditorView: View {
    @Bindable var routine: Routine
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var custom: [CustomExercise]
    @State private var showPicker = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    TextField("Routine name, e.g. Leg Day", text: $routine.name)
                        .font(.title3.weight(.semibold))
                        .listRowBackground(Color.card)
                }
                Section {
                    ForEach(routine.orderedItems) { item in
                        itemRow(item)
                            .listRowBackground(Color.card)
                    }
                    .onMove(perform: move)
                    .onDelete(perform: delete)
                    Button { showPicker = true } label: {
                        Label("Add exercises", systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
                    }
                    .listRowBackground(Color.card)
                } header: {
                    Text("Exercises")
                } footer: {
                    if !routine.items.isEmpty { Text("Drag to reorder. Swipe left to remove.") }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .environment(\.editMode, .constant(.active))
            .navigationTitle(routine.name.isEmpty ? "New routine" : "Edit routine")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showPicker) {
                ExercisePickerView { ids in
                    var order = (routine.items.map(\.order).max() ?? -1) + 1
                    for id in ids {
                        let item = RoutineExercise(exerciseID: id, order: order)
                        context.insert(item)
                        item.routine = routine
                        order += 1
                    }
                }
            }
            .onDisappear {
                if routine.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    if routine.items.isEmpty { context.delete(routine) } else { routine.name = "My routine" }
                }
            }
        }
    }

    private func itemRow(_ item: RoutineExercise) -> some View {
        let info = ExerciseLibrary.shared.exercise(item.exerciseID, custom: custom)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ExerciseThumb(exercise: info, size: 42)
                Text(info?.name ?? "Exercise").font(.subheadline.weight(.semibold)).lineLimit(2)
            }
            HStack(spacing: 8) {
                compactStepper("Sets", value: Binding(get: { item.setCount }, set: { item.setCount = $0 }), range: 1...10, step: 1)
                compactStepper("Reps", value: Binding(get: { item.targetReps }, set: { item.targetReps = $0 }), range: 1...50, step: 1)
                Menu {
                    ForEach([0, 30, 45, 60, 90, 120, 150, 180, 240, 300], id: \.self) { s in
                        Button(s == 0 ? "Off" : TimeInterval(s).clock) { item.restSeconds = s }
                    }
                } label: {
                    VStack(spacing: 1) {
                        Text(item.restSeconds == 0 ? "Off" : TimeInterval(item.restSeconds).clock).font(.number(15))
                        Text("Rest").font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    private func compactStepper(_ label: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int) -> some View {
        HStack(spacing: 0) {
            Button { value.wrappedValue = max(range.lowerBound, value.wrappedValue - step) } label: {
                Image(systemName: "minus").font(.caption.weight(.bold)).frame(width: 28, height: 44)
            }
            VStack(spacing: 1) {
                Text("\(value.wrappedValue)").font(.number(15))
                Text(label).font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            Button { value.wrappedValue = min(range.upperBound, value.wrappedValue + step) } label: {
                Image(systemName: "plus").font(.caption.weight(.bold)).frame(width: 28, height: 44)
            }
        }
        .buttonStyle(.borderless)
        .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func move(from source: IndexSet, to destination: Int) {
        var items = routine.orderedItems
        items.move(fromOffsets: source, toOffset: destination)
        for (i, item) in items.enumerated() { item.order = i }
    }

    private func delete(at offsets: IndexSet) {
        let items = routine.orderedItems
        for i in offsets { context.delete(items[i]) }
    }
}
