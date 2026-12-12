import SwiftData
import SwiftUI

/// Home moves the bundled library was missing. No photos yet, so they show an icon and written steps.
enum ExtraMoves {
    static let infos: [ExerciseInfo] = [
        info("wall-sit", "Wall Sit", "body only", ["quadriceps"], ["glutes"], [
            "Stand with your back flat against a wall, feet about two feet out.",
            "Slide down until your knees are bent about 90 degrees, like sitting in a chair.",
            "Keep your knees over your ankles and your back on the wall.",
            "Hold, breathing steadily, then slide back up."]),
        info("fire-hydrant", "Fire Hydrant", "body only", ["glutes"], ["abductors"], [
            "Start on hands and knees, hands under shoulders, knees under hips.",
            "Keep the knee bent and lift one leg out to the side, like opening a gate.",
            "Lift only as high as you can without tipping your hips.",
            "Lower slowly. Do all reps, then switch sides."]),
        info("side-lying-clamshell", "Side-Lying Clamshell", "body only", ["glutes"], ["abductors"], [
            "Lie on your side, knees bent, heels together, head resting on your arm.",
            "Keep your feet touching and lift your top knee like a clamshell opening.",
            "Don't roll your hips back. Lower slowly.",
            "Do all reps, then switch sides. Add a band above the knees to make it harder."]),
        info("heel-slide", "Heel Slide", "body only", ["abdominals"], [], [
            "Lie on your back, knees bent, feet flat.",
            "Breathe out and gently draw your belly button in toward your spine.",
            "Slowly slide one heel along the floor until the leg is straight, keeping your back still.",
            "Slide it back and switch legs."]),
        info("bird-dog", "Bird Dog", "body only", ["lower back"], ["abdominals", "glutes"], [
            "Start on hands and knees with a flat back.",
            "Reach one arm forward and the opposite leg back until both are level with your body.",
            "Keep your hips square and your core gently tight. Pause.",
            "Return and switch sides."]),
        info("belly-breathing", "Belly Breathing with Core Engage", "body only", ["abdominals"], [], [
            "Lie on your back, knees bent, one hand on your belly.",
            "Breathe in through your nose and let your belly and ribs expand.",
            "Breathe out slowly and gently draw your lower belly in and lift your pelvic floor.",
            "Relax completely, then repeat."]),
        info("donkey-kick", "Donkey Kick", "body only", ["glutes"], ["hamstrings"], photo: "glute-kickback", [
            "Start on hands and knees.",
            "Keep the knee bent and press one foot up toward the ceiling, squeezing your glute.",
            "Don't arch your lower back. Lower with control.",
            "Do all reps, then switch sides."]),
    ]

    private static func info(_ id: String, _ name: String, _ equipment: String, _ primary: [String], _ secondary: [String],
                             photo: String? = nil, _ steps: [String]) -> ExerciseInfo {
        ExerciseInfo(id: id, name: name, category: "strength", equipment: equipment, level: "beginner",
                     primary: primary, secondary: secondary, steps: steps, frames: photo == nil ? 0 : 2, photoID: photo)
    }
}

/// Featured add-on workouts for days she wants something extra.
struct AddOnWorkout: Identifiable {
    struct Item { let exerciseID: String; let sets: Int; let reps: Int }
    enum Kind { case strength([Item]), guided([FlexMove]) }

    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let kind: Kind
    var safety: String?

    var minutes: Int {
        switch kind {
        case .strength(let items): return max(10, items.reduce(0) { $0 + $1.sets * 75 } / 60)
        case .guided(let moves): return max(5, GuidedStep.steps(for: moves).reduce(0) { $0 + $1.seconds + 4 } / 60)
        }
    }

    static func all(coreSafe: Bool) -> [AddOnWorkout] {
        [absAndCore, glutes, vibrationFatLoss(coreSafe: coreSafe), vibrationRecovery]
    }

    static let absAndCore = AddOnWorkout(
        id: "abs-core", title: "Abs & core", subtitle: "Core-safe, no crunches or twists", symbol: "figure.core.training",
        kind: .strength([.init(exerciseID: "belly-breathing", sets: 2, reps: 8), .init(exerciseID: "heel-slide", sets: 2, reps: 10),
                         .init(exerciseID: "pelvic-tilt-into-bridge", sets: 2, reps: 10), .init(exerciseID: "dead-bug", sets: 2, reps: 8),
                         .init(exerciseID: "bird-dog", sets: 2, reps: 8), .init(exerciseID: "side-lying-clamshell", sets: 2, reps: 12)]))

    static let glutes = AddOnWorkout(
        id: "glutes", title: "Glutes", subtitle: "Bodyweight, at home", symbol: "figure.strengthtraining.functional",
        kind: .strength([.init(exerciseID: "butt-lift-bridge", sets: 3, reps: 12), .init(exerciseID: "donkey-kick", sets: 2, reps: 12),
                         .init(exerciseID: "fire-hydrant", sets: 2, reps: 12), .init(exerciseID: "side-lying-clamshell", sets: 2, reps: 15),
                         .init(exerciseID: "wall-sit", sets: 2, reps: 30)]))

    private static let plateSafety = "Check with your doctor before using a vibration plate if you're pregnant, have a pacemaker, joint implants, recent surgery, or a heart or medical condition. Stop if you feel dizzy or unwell."

    static func vibrationFatLoss(coreSafe: Bool) -> AddOnWorkout {
        var moves: [FlexMove] = [
            move("plate-march", "Warm-up march", 120, ["March in place on the plate.", "Lift your knees and swing your arms."], "figure.walk"),
            move("plate-squat", "Squat", 120, ["Feet shoulder-width apart on the plate.", "Sit back and down, then stand tall."], "figure.cross.training"),
            move("plate-lunge", "Alternating lunge", 120, ["Front foot on the plate.", "Step back into a lunge, then switch legs."], "figure.step.training"),
            move("plate-pushup", "Push-up, hands on plate", 60, ["Hands on the plate, body in a straight line.", "Lower your chest, then press up. Knees down is fine."], "figure.strengthtraining.functional"),
            move("plate-side-lunge", "Side lunge", 60, ["One foot on the plate, step wide with the other.", "Sit back into the outside leg, then return."], "figure.flexibility", sides: true),
            move("plate-high-knees", "High knees", 120, ["Drive your knees up at a quick pace.", "Stay light on your feet."], "figure.run"),
            move("plate-plank", "Plank", 60, ["Forearms on the plate, body straight.", "Keep your core tight and breathe."], "figure.core.training"),
            move("plate-cooldown", "Cool-down stretch", 300, ["Plate off. Stretch your legs, hips, back and shoulders.", "Breathe slowly."], "figure.cooldown"),
        ]
        if coreSafe {
            moves[6] = move("plate-bridge-hold", "Glute bridge hold", 60, ["Lie down with feet on the plate.", "Lift your hips and hold, squeezing your glutes."], "figure.core.training")
        }
        return AddOnWorkout(id: "plate-fat-loss", title: "Vibration plate", subtitle: "Fat loss focused · medium to high",
                            symbol: "waveform.path", kind: .guided(moves), safety: plateSafety)
    }

    static let vibrationRecovery = AddOnWorkout(
        id: "plate-recovery", title: "Vibration plate", subtitle: "Recovery & strength · low to medium", symbol: "waveform.path.ecg",
        kind: .guided([
            move("plate-stand", "Relaxed stand", 120, ["Stand comfortably on the plate, knees slightly bent.", "Relax your body."], "figure.stand"),
            move("plate-calf", "Calf raises", 120, ["Rise up on your toes.", "Slowly lower down."], "figure.stand"),
            move("plate-bridge", "Glute bridge", 120, ["Feet on the plate, lying on your back.", "Lift your hips and squeeze your glutes."], "figure.core.training"),
            move("plate-hamstring", "Hamstring stretch", 120, ["Heel on the plate, leg straight.", "Gently lean forward, hold and relax."], "figure.flexibility", sides: true),
            move("plate-balance", "Single-leg balance", 60, ["Stand on one leg on the plate.", "Arms out for balance."], "figure.mind.and.body", sides: true),
            move("plate-hip-flexor", "Hip flexor stretch", 60, ["Front foot on the plate, back knee down.", "Gently press your hips forward."], "figure.flexibility", sides: true),
            move("plate-squat-hold", "Low squat hold", 120, ["Sit into a comfortable squat on the plate.", "Chest up, breathe."], "figure.cross.training"),
            move("plate-breathing", "Deep breathing", 120, ["Sit cross-legged on the plate.", "Slow, deep breaths. Relax."], "wind"),
        ]),
        safety: plateSafety)

    private static func move(_ id: String, _ name: String, _ seconds: Int, _ steps: [String], _ symbol: String, sides: Bool = false) -> FlexMove {
        FlexMove(id: id, name: name, kind: "dynamic", focus: [], seconds: seconds, steps: steps, image: nil, symbol: symbol,
                 sides: sides, level: 1, avoid: [], easier: "", breath: "", sanskrit: "")
    }
}

/// The featured add-ons grid on the Workout tab.
struct AddOnGrid: View {
    var coreSafe: Bool
    var open: (AddOnWorkout) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            ForEach(AddOnWorkout.all(coreSafe: coreSafe)) { a in
                Button { open(a) } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: a.symbol).font(.title3).foregroundStyle(Color.brand)
                        Text(a.title).font(.subheadline.weight(.bold)).foregroundStyle(.primary)
                        Text("\(a.subtitle) · \(a.minutes) min").font(.caption).foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                    .padding(12)
                    .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Preview of an add-on before starting: moves, time and any safety note.
struct AddOnPreview: View {
    let addOn: AddOnWorkout
    var startStrength: ([AddOnWorkout.Item]) -> Void
    var startGuided: ([FlexMove]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    switch addOn.kind {
                    case .strength(let items):
                        ForEach(items, id: \.exerciseID) { i in
                            let info = ExerciseLibrary.shared.exercise(i.exerciseID)
                            HStack(spacing: 12) {
                                ExerciseThumb(exercise: info, size: 40)
                                Text(info?.name ?? i.exerciseID)
                                Spacer()
                                Text(i.exerciseID == "wall-sit" ? "\(i.sets) × \(i.reps) sec" : "\(i.sets) × \(i.reps)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    case .guided(let moves):
                        ForEach(moves) { m in
                            HStack(spacing: 12) {
                                Image(systemName: m.symbol).foregroundStyle(Color.brand).frame(width: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(m.name)
                                    Text(m.steps.first ?? "").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(m.sides ? "\(m.seconds / 60 > 0 ? "\(m.seconds / 60) min" : "\(m.seconds) sec") each" : (m.seconds >= 60 ? "\(m.seconds / 60) min" : "\(m.seconds) sec"))
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("\(addOn.subtitle) · about \(addOn.minutes) min")
                } footer: {
                    if case .guided = addOn.kind {
                        Text("A guided timer runs each move, says its name first, and beeps for the last 5 seconds.")
                    }
                }
                if let safety = addOn.safety {
                    Section { Label(safety, systemImage: "exclamationmark.shield").font(.footnote) }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle(addOn.title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom) {
                Button("Start") {
                    dismiss()
                    switch addOn.kind {
                    case .strength(let items): startStrength(items)
                    case .guided(let moves): startGuided(moves)
                    }
                }
                .buttonStyle(.primary)
                .padding(.horizontal, Metrics.gutter).padding(.bottom, 8)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}
