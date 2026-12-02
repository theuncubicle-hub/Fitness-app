import Foundation
import SwiftData
#if canImport(FoundationModels)
import FoundationModels
#endif

/// A workout the coach described in chat, turned into exercises from the library.
struct CoachWorkoutDraft: Identifiable {
    struct Item: Identifiable {
        let id = UUID()
        var name: String
        /// Library exercise when one matches, else nil (saved as her own exercise).
        var exerciseID: String?
        var sets: Int
        var reps: Int
        var seconds: Int
        var note: String = ""

        var summary: String {
            if seconds > 0 { return "\(sets) × \(seconds >= 60 && seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds) sec")" }
            return "\(sets) × \(max(1, reps))"
        }
    }
    let id = UUID()
    var name: String
    var items: [Item]
    var minutes: Int {
        max(5, items.reduce(0) { total, i in total + i.sets * (i.seconds > 0 ? i.seconds + 30 : max(i.reps, 8) * 4 + 60) } / 60)
    }

    /// Does this reply describe a workout she could save?
    static func looksLikeWorkout(_ text: String) -> Bool {
        let pattern = #"(\d+\s*(sets?|x|×|reps?|rounds?|seconds?|secs?|minutes?|mins?)\b)"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return false }
        let lines = text.components(separatedBy: "\n")
        let hits = lines.filter { re.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
        return hits.count >= 3
    }

    /// Builds a draft from a coach reply: Apple Intelligence when available, else a simple reader.
    static func make(from reply: String, question: String) async -> CoachWorkoutDraft {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), CoachChat.currentStatus() == .available {
            let session = LanguageModelSession(instructions: """
            Turn the workout in the text into a structured list of exercises. Keep the coach's exercises in order.
            Include warm-up and cool-down moves only if they are part of the main list. Use plain exercise names without numbering.
            """)
            if let r = try? await session.respond(to: "Workout text:\n\(reply)", generating: AIWorkout.self).content, !r.exercises.isEmpty {
                let items = r.exercises.map { Item(name: $0.name, exerciseID: nil, sets: max(1, $0.sets), reps: max(0, $0.reps), seconds: max(0, $0.seconds)) }
                return CoachWorkoutDraft(name: r.name.isEmpty ? defaultName(question) : r.name, items: matched(items))
            }
        }
        #endif
        return CoachWorkoutDraft(name: defaultName(question), items: matched(parse(reply)))
    }

    private static func defaultName(_ question: String) -> String {
        let q = question.lowercased()
        if q.contains("ab") || q.contains("core") { return "Core workout" }
        if q.contains("glute") { return "Glutes workout" }
        if q.contains("leg") { return "Legs workout" }
        if q.contains("arm") { return "Arms workout" }
        return "Coach workout"
    }

    /// Reads lines like "**Glute bridge**: 3 sets of 12 reps" or "2. Plank – 3 x 30 seconds".
    static func parse(_ text: String) -> [Item] {
        var items: [Item] = []
        for raw in text.components(separatedBy: "\n") {
            var line = raw.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces)
            line = line.replacingOccurrences(of: #"^(\d+[\.\)]|[-•*])\s*"#, with: "", options: .regularExpression)
            guard let numbers = line.range(of: #"\d+\s*(sets?|x|×|reps?|rounds?|seconds?|secs?|minutes?|mins?)"#, options: [.regularExpression, .caseInsensitive]) else { continue }
            var name = String(line[..<numbers.lowerBound])
            name = name.replacingOccurrences(of: #"[:\-–—(]+\s*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            guard name.count >= 3, name.count <= 50, !name.lowercased().hasPrefix("rest") else { continue }
            let rest = line[numbers.lowerBound...].lowercased()
            func value(_ p: String) -> Int? {
                guard let r = rest.range(of: p, options: .regularExpression) else { return nil }
                return Int(rest[r].filter(\.isNumber))
            }
            let sets = value(#"\d+\s*(sets?|rounds?|x|×)"#) ?? 1
            var seconds = value(#"\d+\s*(seconds?|secs?)"#) ?? 0
            if let m = value(#"\d+\s*(minutes?|mins?)"#) { seconds = m * 60 }
            let reps = value(#"\d+\s*reps?"#) ?? (seconds > 0 ? 0 : 10)
            items.append(Item(name: name, exerciseID: nil, sets: sets, reps: reps, seconds: seconds))
        }
        return items
    }

    /// Matches each name to the closest exercise in the library.
    static func matched(_ items: [Item]) -> [Item] {
        let lib = ExerciseLibrary.shared.all
        func words(_ s: String) -> Set<String> {
            Set(s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count > 2 && !["the", "and", "with", "your"].contains($0) })
        }
        return items.map { item in
            var out = item
            let target = item.name.lowercased()
            if let exact = lib.first(where: { $0.name.lowercased() == target }) { out.exerciseID = exact.id; return out }
            let w = words(item.name)
            guard !w.isEmpty else { return out }
            let best = lib.map { e -> (ExerciseInfo, Double) in
                let ew = words(e.name)
                let overlap = Double(w.intersection(ew).count)
                return (e, overlap / Double(max(w.count, ew.count)))
            }.max { $0.1 < $1.1 }
            if let best, best.1 >= 0.6 { out.exerciseID = best.0.id }
            return out
        }
    }

    /// Saves it as a routine in My workouts. Unmatched moves become her own exercises.
    @discardableResult
    func save(in context: ModelContext) -> Routine {
        let routine = Routine(name: name.isEmpty ? "Coach workout" : name)
        routine.notes = "Built with your coach"
        context.insert(routine)
        for (i, item) in items.enumerated() {
            var id = item.exerciseID
            if id == nil {
                let custom = CustomExercise(name: item.name, muscle: "other", equipment: "body only")
                custom.notes = item.note
                context.insert(custom)
                id = custom.id
            }
            let re = RoutineExercise(exerciseID: id!, order: i, setCount: item.sets,
                                     targetReps: item.seconds > 0 ? item.seconds : max(1, item.reps), restSeconds: 45)
            context.insert(re)
            re.routine = routine
        }
        try? context.save()
        return routine
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct AIWorkout {
    @Guide(description: "A short name for the workout, 2 to 4 words, for example 'Core rebuild'")
    var name: String
    @Guide(description: "Each exercise in the workout, in order")
    var exercises: [AIWorkoutExercise]
}

@available(iOS 26.0, *)
@Generable
struct AIWorkoutExercise {
    @Guide(description: "The exercise name only, for example 'Glute bridge'")
    var name: String
    @Guide(description: "Number of sets or rounds; 1 if not stated")
    var sets: Int
    @Guide(description: "Reps per set; 0 if the exercise is timed")
    var reps: Int
    @Guide(description: "Seconds per set if timed, otherwise 0")
    var seconds: Int
}
#endif

/// This week's extras and swaps she added from the coach. Kept on the phone.
enum WeekAdditions {
    struct Entry: Codable, Hashable {
        var weekStart: Date
        var routineID: UUID
        /// Plan day it replaces this week, or nil for an extra.
        var replacesDayID: String?
    }

    private static let key = "weekAdditions"

    static var weekStart: Date { Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date().startOfDay }

    static func all() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONDecoder().decode([Entry].self, from: data) else { return [] }
        return list.filter { $0.weekStart >= weekStart.adding(days: -1) }
    }

    static func add(_ e: Entry) {
        var list = all().filter { !($0.replacesDayID != nil && $0.replacesDayID == e.replacesDayID) }
        list.append(e)
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func remove(routineID: UUID) {
        let list = all().filter { $0.routineID != routineID }
        if let data = try? JSONEncoder().encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func replacement(for dayID: String) -> UUID? { all().first { $0.replacesDayID == dayID }?.routineID }
    static var extras: [UUID] { all().filter { $0.replacesDayID == nil }.map(\.routineID) }
}
