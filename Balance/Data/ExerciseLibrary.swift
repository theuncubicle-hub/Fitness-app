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
    /// Use another exercise's demo photos (when this one's own photos don't match).
    var photoID: String? = nil

    var primaryMuscle: String { primary.first?.capitalized ?? "Other" }
    var equipmentLabel: String { equipment.capitalized }
    var isCustom: Bool { id.hasPrefix("custom-") }
    /// The demo shows a second person helping (partner stretches and partner drills).
    var needsPartner: Bool { Self.partnerIDs.contains(id) }
    static let partnerIDs: Set<String> = [
        "adductor-groin", "behind-head-chest-stretch", "floor-glute-ham-raise", "hyperextensions-with-no-hyperextension-bench",
        "lying-bent-leg-groin", "lying-crossover", "lying-glute", "lying-hamstring", "lying-prone-quadriceps",
        "medicine-ball-chest-pass", "medicine-ball-full-twist", "overhead-lat", "overhead-triceps", "prone-manual-hamstring",
        "seated-biceps", "seated-front-deltoid", "seated-glute", "seated-hamstring", "standing-towel-triceps-extension",
    ]
    /// Cardio and stretches are logged by time/reps without weight by default.
    var usesWeight: Bool { !["body only", "bands", "foam roll", "other"].contains(equipment) || category == "powerlifting" }

    static func custom(_ c: CustomExercise) -> ExerciseInfo {
        ExerciseInfo(id: c.id, name: c.name, category: "strength", equipment: c.equipment.lowercased(),
                     level: "", primary: [c.muscle.lowercased()], secondary: [],
                     steps: c.notes.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }, frames: 0)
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
            all = ExerciseFixes.apply(to: list) + ExtraMoves.infos + ActivityCatalog.infos
        } else {
            all = ExtraMoves.infos + ActivityCatalog.infos
        }
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    }

    func exercise(_ id: String, custom: [CustomExercise] = []) -> ExerciseInfo? {
        if let e = byID[id] { return e }
        return custom.first { $0.id == id }.map(ExerciseInfo.custom)
    }

    func imageURL(_ exercise: ExerciseInfo, frame: Int) -> URL? {
        guard frame < exercise.frames else { return nil }
        return mediaURL?.appendingPathComponent("\(exercise.photoID ?? exercise.id)_\(frame).jpg")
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
    var interval: Double = 1.3
    @State private var showSecond = false

    var body: some View {
        let lib = ExerciseLibrary.shared
        ZStack {
            Color.white
            if let first = lib.image(exercise, frame: 0) {
                // A soft, blurred copy fills the frame so tall or extra-wide photos sit in the same
                // shape as the rest instead of a narrow strip with empty sides.
                Image(uiImage: first).resizable().scaledToFill()
                    .blur(radius: 22).opacity(0.55)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
                    .accessibilityHidden(true)
                Image(uiImage: first).resizable().scaledToFit()
                if let second = lib.image(exercise, frame: 1) {
                    Image(uiImage: second).resizable().scaledToFit()
                        .opacity(showSecond ? 1 : 0)
                }
            } else {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.brand)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.brand.opacity(0.1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: exercise.id) {
            guard exercise.frames > 1 else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                withAnimation(.easeInOut(duration: 0.7)) { showSecond.toggle() }
            }
        }
    }
}

/// Small still thumbnail for lists.
/// One consistent icon per body area for every exercise. Photos live in the exercise's how-to page.
struct ExerciseThumb: View {
    let exercise: ExerciseInfo?
    var size: CGFloat = 48
    /// Guided sessions show the demo photo instead.
    var photo = false

    var body: some View {
        Group {
            if photo, let exercise, let img = ExerciseLibrary.shared.image(exercise, frame: 0) {
                Image(uiImage: img).resizable().scaledToFill().background(Color.white)
            } else {
                let area = BodyArea.of(exercise)
                Image(systemName: exercise.flatMap(ActivityCatalog.symbol(for:)) ?? area.symbol)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(area.color)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(area.color.opacity(0.14))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .accessibilityHidden(true)
    }
}

enum BodyArea {
    case legs, back, chest, shoulders, arms, core, stretch, cardio, sports, other

    static func of(_ e: ExerciseInfo?) -> BodyArea {
        guard let e else { return .other }
        if e.category == "sports" { return .sports }
        if e.category == "cardio" || ActivityCatalog.isTimeBased(e) { return .cardio }
        if e.category == "stretching" { return .stretch }
        switch e.primary.first ?? "" {
        case "quadriceps", "hamstrings", "calves", "glutes", "adductors", "abductors": return .legs
        case "lats", "middle back", "lower back", "traps": return .back
        case "chest": return .chest
        case "shoulders", "neck": return .shoulders
        case "biceps", "triceps", "forearms": return .arms
        case "abdominals": return .core
        default: return .other
        }
    }

    var symbol: String {
        switch self {
        case .legs: return "figure.strengthtraining.functional"
        case .back: return "figure.climbing"
        case .chest: return "figure.strengthtraining.traditional"
        case .shoulders: return "figure.arms.open"
        case .arms: return "dumbbell.fill"
        case .core: return "figure.core.training"
        case .stretch: return "figure.flexibility"
        case .cardio: return "heart.fill"
        case .sports: return "sportscourt.fill"
        case .other: return "figure.mixed.cardio"
        }
    }

    var color: Color {
        let hex: UInt32
        switch self {
        case .legs: hex = 0x0E7C7B
        case .back: hex = 0x2559B8
        case .chest: hex = 0x7A5AD8
        case .shoulders: hex = 0x4B5BC4
        case .arms: hex = 0x9A4FB0
        case .core: hex = 0xB07A0E
        case .stretch: hex = 0x2E8A5A
        case .cardio: hex = 0xC0392B
        case .sports: hex = 0xC2650E
        case .other: hex = 0x56686C
        }
        return Color(uiColor: UIColor(hex: hex))
    }
}


/// Corrections to the bundled exercise library: a few entries had photos and steps for a different
/// (gym) exercise with the same name, some "no equipment" moves actually need gear, and home moves we added.
enum ExerciseFixes {
    private struct Fix: Decodable {
        let name: String?
        let equipment: String?
        let steps: [String]?
        /// Absent keeps the original photos, "" means no photo (show the icon), anything else borrows that exercise's photos.
        let photo: String?
    }
    private struct Added: Decodable {
        let id: String
        let name: String
        let equipment: String
        let primary: [String]
        let secondary: [String]
        let photo: String?
        let category: String?
        let steps: [String]
    }
    private struct File: Decodable {
        let fixes: [String: Fix]
        let added: [Added]
        let retagOther: [String]
    }

    static func apply(to list: [ExerciseInfo]) -> [ExerciseInfo] {
        guard let url = Bundle.main.url(forResource: "exercise_fixes", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else { return list }
        let byID = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let retag = Set(file.retagOther)
        var out = list.map { e -> ExerciseInfo in
            if let f = file.fixes[e.id] {
                var photo: String? = nil
                var frames = e.frames
                if let p = f.photo {
                    if p.isEmpty { frames = 0 } else { photo = p; frames = byID[p]?.frames ?? 0 }
                }
                return ExerciseInfo(id: e.id, name: f.name ?? e.name, category: e.category, equipment: f.equipment ?? e.equipment,
                                    level: e.level, primary: e.primary, secondary: e.secondary, steps: f.steps ?? e.steps,
                                    frames: frames, photoID: photo)
            }
            if retag.contains(e.id) {
                return ExerciseInfo(id: e.id, name: e.name, category: e.category, equipment: "other", level: e.level,
                                    primary: e.primary, secondary: e.secondary, steps: e.steps, frames: e.frames)
            }
            return e
        }
        for a in file.added where byID[a.id] == nil {
            let frames = a.photo.flatMap { byID[$0]?.frames } ?? 0
            out.append(ExerciseInfo(id: a.id, name: a.name, category: a.category ?? "strength", equipment: a.equipment,
                                    level: "beginner", primary: a.primary, secondary: a.secondary, steps: a.steps,
                                    frames: frames, photoID: a.photo))
        }
        return out
    }
}
