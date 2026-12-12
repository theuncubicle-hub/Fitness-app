import Foundation

/// Moves done one side at a time, where the target reps are for each side.
enum ExerciseSides {
    private static let perSideIDs: Set<String> = [
        "bird-dog", "fire-hydrant", "side-lying-clamshell", "donkey-kick", "heel-slide", "dead-bug",
    ]

    private static let perSideWords = [
        "single-leg", "single leg", "single-arm", "single arm", "one-arm", "one arm", "one-leg", "one leg",
        "one-legged", "alternating", "side plank", "split squat", "lunge", "step-up", "step up",
    ]

    static func isPerSide(id: String, name: String) -> Bool {
        if perSideIDs.contains(id) { return true }
        let n = name.lowercased()
        return perSideWords.contains { n.contains($0) }
    }

    /// "8" or "8–10", from a workout exercise's target or its first set.
    static func repText(_ e: WorkoutExercise) -> String? {
        if e.repHigh > 0 { return e.repLow == e.repHigh || e.repLow == 0 ? "\(e.repHigh)" : "\(e.repLow)–\(e.repHigh)" }
        let first = e.orderedSetsForTarget.first?.reps ?? 0
        return first > 0 ? "\(first)" : nil
    }
}

extension WorkoutExercise {
    /// Working sets in order (warm-up sets left out).
    var orderedSetsForTarget: [WorkoutSet] {
        sets.filter { $0.kind != .warmup }.sorted { $0.order < $1.order }
    }
}

extension CoachContext {
    /// What she's doing right now, so the coach answers about this exercise and nothing else.
    static func workoutDetail(_ e: WorkoutExercise, workoutName: String) -> String {
        let timed = CoachLibrary.shared.exercise(e.exerciseID)?.isTimed == true
        let unit = timed ? "seconds" : "reps"
        let setCount = e.orderedSetsForTarget.count
        var s = "Right now they are doing \(e.name) in their \"\(workoutName)\" workout"
        if let reps = ExerciseSides.repText(e) {
            s += ": \(setCount) \(setCount == 1 ? "set" : "sets") of \(reps) \(unit)."
            if ExerciseSides.isPerSide(id: e.exerciseID, name: e.name) {
                s += " This move is done one side at a time, so the \(reps) \(unit) are for EACH side (\(reps) on one side, then \(reps) on the other, or alternating sides)"
                if let n = Int(reps) { s += ", which is \(n * 2) total per set" }
                s += "."
            } else {
                s += " Both sides work together, so each rep counts once."
            }
        } else {
            s += "."
        }
        return s
    }
}
