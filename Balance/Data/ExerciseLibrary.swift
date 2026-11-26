import Foundation
import SwiftUI
import UIKit

/// One exercise from the bundled library (or one she created).
struct ExerciseInfo: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let category: String
    let equipment: String
    let level: String
    let primary: [String]
    let secondary: [String]
    let steps: [String]
    let frames: Int

    var primaryMuscle: String { primary.first?.capitalized ?? "Other" }
    var equipmentLabel: String { equipment.capitalized }
    var isCustom: Bool { id.hasPrefix("custom-") }
    /// Cardio and stretches are logged by time/reps without weight by default.
    var usesWeight: Bool { !["body only", "bands", "foam roll", "other"].contains(equipment) || category == "powerlifting" }

    static func custom(_ c: CustomExercise) -> ExerciseInfo {
        ExerciseInfo(id: c.id, name: c.name, category: "strength", equipment: c.equipment.lowercased(),
                     level: "", primary: [c.muscle.lowercased()], secondary: [], steps: [], frames: 0)
    }
}

final class ExerciseLibrary {
    static let shared = ExerciseLibrary()

    let all: [ExerciseInfo]
    private let byID: [String: ExerciseInfo]
    private let mediaURL: URL?

    static let muscleGroups = ["abdominals", "biceps", "calves", "chest", "forearms", "glutes", "hamstrings",
                               "lats", "lower back", "middle back", "neck", "quadriceps", "shoulders", "traps", "triceps",
                               "abductors", "adductors"]
    static let equipmentTypes = ["barbell", "dumbbell", "machine", "cable", "body only", "kettlebells", "bands",
                                 "e-z curl bar", "medicine ball", "exercise ball", "foam roll", "other"]

    private init() {
        mediaURL = Bundle.main.url(forResource: "ExerciseMedia", withExtension: nil)
        if let url = Bundle.main.url(forResource: "exercises", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([ExerciseInfo].self, from: data) {
            all = list + ActivityCatalog.infos
        } else {
            all = ActivityCatalog.infos
        }
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func exercise(_ id: String, custom: [CustomExercise] = []) -> ExerciseInfo? {
        if let e = byID[id] { return e }
        return custom.first { $0.id == id }.map(ExerciseInfo.custom)
    }

    func imageURL(_ exercise: ExerciseInfo, frame: Int) -> URL? {
        guard frame < exercise.frames else { return nil }
        return mediaURL?.appendingPathComponent("\(exercise.id)_\(frame).jpg")
    }

    private let cache = NSCache<NSString, UIImage>()

    func image(_ exercise: ExerciseInfo, frame: Int) -> UIImage? {
        guard let url = imageURL(exercise, frame: frame) else { return nil }
        let key = url.lastPathComponent as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }
}

/// Plays the two demo photos back and forth so the movement reads like an animation.
struct ExerciseAnimation: View {
    let exercise: ExerciseInfo
    var cornerRadius: CGFloat = Metrics.smallCorner
    var interval: Double = 0.9
    @State private var showSecond = false

    var body: some View {
        let lib = ExerciseLibrary.shared
        ZStack {
            Color.white
            if let first = lib.image(exercise, frame: 0) {
                Image(uiImage: first).resizable().scaledToFit()
                if let second = lib.image(exercise, frame: 1) {
                    Image(uiImage: second).resizable().scaledToFit()
                        .opacity(showSecond ? 1 : 0)
                }
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor.opacity(0.1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: exercise.id) {
            guard exercise.frames > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                withAnimation(.easeInOut(duration: 0.35)) { showSecond.toggle() }
            }
        }
    }
}

/// Small still thumbnail for lists.
struct ExerciseThumb: View {
    let exercise: ExerciseInfo?
    var size: CGFloat = 48

    var body: some View {
        Group {
            if let exercise, let img = ExerciseLibrary.shared.image(exercise, frame: 0) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Image(systemName: exercise.flatMap(ActivityCatalog.symbol(for:)) ?? "dumbbell.fill")
                    .font(.system(size: size * 0.38))
                    .foregroundStyle(Color.accentColor)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor.opacity(0.12))
            }
        }
        .frame(width: size, height: size)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
