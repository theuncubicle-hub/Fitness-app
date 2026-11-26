import SwiftData
import SwiftUI

/// A finished workout.
struct WorkoutDetailView: View {
    let workout: Workout
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var custom: [CustomExercise]
    @State private var confirmDelete = false
    @State private var savedRoutine = false
    @State private var editTimes = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(workout.name).font(.title2.weight(.bold))
                    HStack {
                        Text(workout.startedAt.formatted(date: .complete, time: .shortened))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Spacer()
                        Button("Edit times") { editTimes = true }.font(.subheadline.weight(.semibold))
                    }
                }
                HStack(spacing: 22) {
                    StatValue(value: workout.duration.shortDuration, caption: "Time")
                    StatValue(value: Units.weight(workout.volumeKg, metric: profile.usesMetric, decimals: 0), caption: "Volume")
                    StatValue(value: "\(workout.completedSets.count)", caption: "Sets")
                    if workout.activeCalories > 0 { StatValue(value: workout.activeCalories.whole, caption: "Cal") }
                    if workout.averageHeartRate > 0 { StatValue(value: workout.averageHeartRate.whole, caption: "Avg BPM") }
                }
                .card()

                ForEach(workout.orderedExercises) { exercise in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 12) {
                            ExerciseThumb(exercise: ExerciseLibrary.shared.exercise(exercise.exerciseID, custom: custom), size: 40)
                            Text(exercise.name).font(.headline)
                        }
                        ForEach(Array(exercise.orderedSets.enumerated()), id: \.offset) { i, set in
                            HStack {
                                Text(set.kind == .normal ? "\(i + 1)" : set.kind.short)
                                    .font(.number(14, weight: .bold)).foregroundStyle(.secondary).frame(width: 24)
                                Text("\(Units.weight(set.weightKg, metric: profile.usesMetric)) × \(set.reps)")
                                    .font(.subheadline.monospacedDigit())
                                Spacer()
                            }
                        }
                        if !exercise.notes.isEmpty {
                            Text(exercise.notes).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .card()
                }

                Button(savedRoutine ? "Saved as a routine" : "Save as routine") { saveAsRoutine() }
                    .buttonStyle(.soft)
                    .disabled(savedRoutine)
                    .frame(maxWidth: .infinity)
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .sheet(isPresented: $editTimes) {
            WorkoutTimesEditor(workout: workout).presentationDetents([.medium])
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button("Delete workout", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .confirmationDialog("Delete this workout?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                context.delete(workout)
                dismiss()
            }
        } message: {
            Text("This removes it from Balance. A copy saved in Apple Health stays there.")
        }
    }

    private func saveAsRoutine() {
        let routine = Routine(name: workout.name)
        context.insert(routine)
        for (i, exercise) in workout.orderedExercises.enumerated() {
            let sets = exercise.sets.filter { $0.kind == .normal }
            let item = RoutineExercise(exerciseID: exercise.exerciseID, order: i, setCount: max(1, sets.count),
                                       targetReps: sets.first?.reps ?? 10, restSeconds: exercise.restSeconds)
            context.insert(item)
            item.routine = routine
        }
        savedRoutine = true
        Haptics.success()
    }
}


/// Fix when a finished workout started and ended.
struct WorkoutTimesEditor: View {
    @Bindable var workout: Workout
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date()

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Started", selection: $start, in: ...Date())
                DatePicker("Ended", selection: $end, in: start...max(start, Date()))
                LabeledContent("Length", value: max(0, end.timeIntervalSince(start)).shortDuration)
                if workout.recordedByWatch {
                    Text("Your Apple Watch already saved this workout to Apple Health. This changes it in Balance only.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Workout times")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        workout.startedAt = start
                        workout.endedAt = max(end, start)
                        workout.pausedSeconds = 0
                        workout.pausedAt = nil
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                start = workout.startedAt
                end = workout.endedAt ?? Date()
            }
        }
    }
}
