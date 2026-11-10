import AVFoundation
import SwiftData
import SwiftUI

/// One timed step in a warm-up, cool-down, stretch or yoga session.
struct GuidedStep: Identifiable, Hashable {
    let id = UUID()
    let move: FlexMove
    let seconds: Int
    let side: String?

    static func steps(for moves: [FlexMove], holdScale: Double = 1) -> [GuidedStep] {
        moves.flatMap { m -> [GuidedStep] in
            let s = max(15, Int(Double(m.seconds) * holdScale))
            return m.sides ? [GuidedStep(move: m, seconds: s, side: "Left side"), GuidedStep(move: m, seconds: s, side: "Right side")]
                           : [GuidedStep(move: m, seconds: s, side: nil)]
        }
    }
}

/// Plays a session: demo, steps, timer ring, auto-advance and optional voice cues.
struct GuidedSessionView: View {
    let title: String
    let steps: [GuidedStep]
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var remaining = 0
    @State private var running = false
    @State private var finished = false
    @AppStorage("guidedVoice") private var voice = true
    @State private var speaker = AVSpeechSynthesizer()

    private var step: GuidedStep? { steps.indices.contains(index) ? steps[index] : nil }
    private var totalMinutes: Int { max(1, steps.reduce(0) { $0 + $1.seconds } / 60) }

    var body: some View {
        NavigationStack {
            Group {
                if finished { doneView } else if let step { stepView(step) }
            }
            .padding(Metrics.gutter)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { stop(); dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button { voice.toggle() } label: { Image(systemName: voice ? "speaker.wave.2" : "speaker.slash") }
                        .accessibilityLabel(voice ? "Turn off voice cues" : "Turn on voice cues")
                }
            }
        }
        .onAppear { if let s = step { remaining = s.seconds } }
        .task(id: running) {
            guard running else { return }
            while running && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard running else { break }
                if remaining > 1 {
                    remaining -= 1
                    if remaining == 3 { Haptics.tap() }
                } else {
                    advance()
                }
            }
        }
        .onDisappear { stop() }
    }

    private func stepView(_ s: GuidedStep) -> some View {
        VStack(spacing: 16) {
            Text("\(index + 1) of \(steps.count)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Group {
                if let ex = s.move.exercise {
                    ExerciseAnimation(exercise: ex, cornerRadius: Metrics.corner, interval: 1.4)
                } else {
                    Image(systemName: s.move.symbol)
                        .font(.system(size: 80, weight: .light))
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous))
                }
            }
            .frame(height: 220)

            VStack(spacing: 4) {
                Text(s.move.name).font(.title2.weight(.bold)).multilineTextAlignment(.center)
                if !s.move.sanskrit.isEmpty { Text(s.move.sanskrit).font(.subheadline).foregroundStyle(.secondary) }
                if let side = s.side { Text(side).font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor) }
            }

            ZStack {
                ProgressRing(progress: s.seconds > 0 ? Double(s.seconds - remaining) / Double(s.seconds) : 0, lineWidth: 8)
                Text(TimeInterval(remaining).clock).font(.number(28, weight: .bold).monospacedDigit())
            }
            .frame(width: 110, height: 110)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(s.move.steps.enumerated()), id: \.offset) { i, text in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(i + 1).").font(.subheadline.weight(.semibold)).foregroundStyle(Color.accentColor)
                        Text(text).font(.subheadline)
                    }
                }
                if !s.move.easier.isEmpty {
                    Label(s.move.easier, systemImage: "hand.thumbsup").font(.footnote).foregroundStyle(.secondary).padding(.top, 2)
                }
                if !s.move.breath.isEmpty {
                    Label(s.move.breath, systemImage: "wind").font(.footnote).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)

            Spacer(minLength: 0)
            HStack(spacing: 28) {
                Button { go(to: index - 1) } label: { Image(systemName: "backward.fill").font(.title2) }
                    .disabled(index == 0)
                Button {
                    running.toggle()
                    if running { speak(s) }
                } label: {
                    Image(systemName: running ? "pause.fill" : "play.fill")
                        .font(.title)
                        .foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                        .background(Color.accentColor, in: Circle())
                }
                Button { advance() } label: { Image(systemName: "forward.fill").font(.title2) }
            }
            .buttonStyle(.plain)
        }
    }

    private var doneView: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(Color.positive)
            Text("Session complete").font(.title2.weight(.bold))
            Text("\(totalMinutes) minutes of \(title.lowercased()). Nice work.").foregroundStyle(.secondary)
            Spacer()
            Button("Done") { dismiss() }.buttonStyle(.primary)
        }
    }

    private func go(to i: Int) {
        guard steps.indices.contains(i) else { return }
        index = i
        remaining = steps[i].seconds
        if running { speak(steps[i]) }
    }

    private func advance() {
        if index + 1 < steps.count {
            Haptics.success()
            go(to: index + 1)
        } else {
            running = false
            finished = true
            Haptics.success()
            if voice { say("Session complete. Nice work.") }
        }
    }

    private func speak(_ s: GuidedStep) {
        guard voice else { return }
        var text = s.move.name
        if let side = s.side { text += ", \(side.lowercased())" }
        text += ". \(s.seconds) seconds."
        say(text)
    }

    private func say(_ text: String) {
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.duckOthers, .mixWithOthers])
        let u = AVSpeechUtterance(string: text)
        u.rate = 0.48
        speaker.stopSpeaking(at: .immediate)
        speaker.speak(u)
    }

    private func stop() {
        running = false
        speaker.stopSpeaking(at: .immediate)
    }
}

/// Stretching and yoga: ready-made routines, a quick session builder and the pose library.
struct FlexibilityView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var minutes = 10
    @State private var focus = "fullBody"
    @State private var yoga = true
    @State private var session: SessionLaunch?
    @State private var detail: FlexMove?

    struct SessionLaunch: Identifiable {
        let id = UUID()
        let title: String
        let steps: [GuidedStep]
    }

    private let focuses: [(String, String)] = [("fullBody", "Full body"), ("hips", "Hips"), ("hamstrings", "Hamstrings"),
                                               ("lowerBack", "Lower back"), ("shoulders", "Shoulders and neck"), ("relax", "Relax and sleep")]

    var body: some View {
        let input = Coach.input(profile: profile, context: context)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Build a session").font(.headline)
                    Picker("Style", selection: $yoga) {
                        Text("Yoga").tag(true)
                        Text("Stretching").tag(false)
                    }
                    .pickerStyle(.segmented)
                    PickerCard(title: "Time", options: [5, 10, 15, 20, 30], label: { "\($0) min" }, selection: $minutes)
                    PickerCard(title: "Focus", options: focuses.map(\.0), label: { key in focuses.first { $0.0 == key }?.1 ?? key }, selection: $focus)
                    Button("Start \(minutes)-minute session") {
                        let moves = ProgramEngine.flexSession(minutes: minutes, focus: focus, yoga: yoga, input: input)
                        let base = GuidedStep.steps(for: moves)
                        let total = Double(base.reduce(0) { $0 + $1.seconds })
                        let scale = total > 0 ? min(2.0, max(1.0, Double(minutes * 60) * 0.85 / total)) : 1
                        session = SessionLaunch(title: yoga ? "Yoga" : "Stretching", steps: GuidedStep.steps(for: moves, holdScale: scale))
                    }
                    .buttonStyle(.primary)
                }
                .card()

                SectionTitle(title: "Routines")
                ForEach(CoachLibrary.shared.routines) { r in
                    Button {
                        let moves = ProgramEngine.filterMoves(r.moves, input: input)
                        session = SessionLaunch(title: r.name, steps: GuidedStep.steps(for: moves))
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: r.style == "yoga" ? "figure.yoga" : "figure.flexibility")
                                .font(.title3).foregroundStyle(Color.accentColor)
                                .frame(width: 44, height: 44)
                                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(r.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text("\(r.minutes) min · \(r.detail)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                            }
                            Spacer()
                            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                        }
                        .card(padding: 12)
                    }
                    .buttonStyle(.plain)
                }

                SectionTitle(title: "Poses and stretches")
                ForEach(CoachLibrary.shared.moves.filter { $0.kind != "breath" }) { m in
                    Button { detail = m } label: {
                        HStack(spacing: 12) {
                            FlexThumb(move: m)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                Text(m.isYoga ? (m.sanskrit.isEmpty ? "Yoga" : m.sanskrit) : m.isDynamic ? "Warm-up move" : "Stretch")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 40)
        }
        .screenBackground()
        .navigationTitle("Stretch and yoga")
        .fullScreenCover(item: $session) { s in GuidedSessionView(title: s.title, steps: s.steps) }
        .sheet(item: $detail) { m in
            NavigationStack { FlexMoveDetail(move: m) }.presentationDetents([.large])
        }
    }
}

struct FlexThumb: View {
    let move: FlexMove
    var size: CGFloat = 46
    var body: some View {
        if let ex = move.exercise {
            ExerciseThumb(exercise: ex, size: size)
        } else {
            Image(systemName: move.symbol)
                .font(.system(size: size * 0.42))
                .foregroundStyle(Color.accentColor)
                .frame(width: size, height: size)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

struct FlexMoveDetail: View {
    let move: FlexMove
    @Environment(\.dismiss) private var dismiss
    @State private var play = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let ex = move.exercise {
                    ExerciseAnimation(exercise: ex, cornerRadius: Metrics.corner).aspectRatio(4 / 3, contentMode: .fit)
                }
                Text(move.name).font(.title2.weight(.bold))
                if !move.sanskrit.isEmpty { Text(move.sanskrit).foregroundStyle(.secondary) }
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(move.steps.enumerated()), id: \.offset) { i, s in
                        HStack(alignment: .top, spacing: 10) {
                            Text("\(i + 1)").font(.number(13, weight: .bold)).foregroundStyle(Color.accentColor)
                                .frame(width: 24, height: 24).background(Color.accentColor.opacity(0.12), in: Circle())
                            Text(s).font(.subheadline)
                        }
                    }
                }
                .card()
                if !move.easier.isEmpty { Label("Easier: \(move.easier)", systemImage: "hand.thumbsup").font(.subheadline).card() }
                if !move.breath.isEmpty { Label(move.breath, systemImage: "wind").font(.subheadline).card() }
                Label("Hold about \(move.seconds) seconds\(move.sides ? " each side" : "")", systemImage: "timer").font(.subheadline).card()
                Button("Try it now") { play = true }.buttonStyle(.primary)
            }
            .padding(Metrics.gutter)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        .fullScreenCover(isPresented: $play) { GuidedSessionView(title: move.name, steps: GuidedStep.steps(for: [move])) }
    }
}
