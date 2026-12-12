import CoreMotion
import HealthKit
import Observation
import SwiftData
import SwiftUI

/// Runs a guided walk: timing, pace feedback, sounds, voice, stats and the Live Activity.
@MainActor
@Observable
final class WalkSessionModel {
    let program: WalkProgram
    let metric: Bool
    let bodyWeightKg: Double
    let firstName: String

    private(set) var index = 0
    private(set) var remaining = 0
    private(set) var elapsed: TimeInterval = 0
    private(set) var paused = false
    private(set) var finished = false
    private(set) var steps = 0
    private(set) var distanceM: Double = 0
    private(set) var cadence = 0
    private(set) var lastCue = ""
    private(set) var celebrate = 0
    private(set) var voiceOn = true
    private(set) var chimesOn = true
    private(set) var beatOn: Bool

    func setVoice(_ on: Bool) { voiceOn = on; audio.voiceOn = on }
    func setChimes(_ on: Bool) { chimesOn = on; audio.chimesOn = on }
    func setBeat(_ on: Bool) { beatOn = on; audio.setBeat(on && !paused ? segment.cadence : 0) }

    @ObservationIgnored private let audio = WalkAudio()
    @ObservationIgnored private let pedometer = CMPedometer()
    @ObservationIgnored private var startDate = Date()
    @ObservationIgnored private var segmentElapsed: TimeInterval = 0
    @ObservationIgnored private var lastTick = Date()
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var announced = Set<String>()
    @ObservationIgnored private var lastPaceCheck: TimeInterval = 0
    @ObservationIgnored private var paceChecks = 0
    @ObservationIgnored private var nextMilestone = 1000
    @ObservationIgnored private var stepsBeforeWalk = 0
    @ObservationIgnored private var stepGoal = 0
    @ObservationIgnored private var lastActivityUpdate = Date.distantPast
    /// False on the Ready screen; true once she taps Start.
    private(set) var started = false
    /// Start and end the matching workout on her Apple Watch.
    var useWatch = true

    init(program: WalkProgram, metric: Bool, bodyWeightKg: Double, firstName: String, stepsToday: Int, stepGoal: Int) {
        self.program = program
        self.metric = metric
        self.bodyWeightKg = bodyWeightKg
        self.firstName = firstName
        self.beatOn = program.usesMetronome
        self.stepsBeforeWalk = stepsToday
        self.stepGoal = stepGoal
        remaining = program.segments.first?.seconds ?? 0
    }

    var segment: WalkSegment { program.segments[min(index, program.segments.count - 1)] }
    var nextSegment: WalkSegment? { index + 1 < program.segments.count ? program.segments[index + 1] : nil }
    var segmentProgress: Double { segment.seconds > 0 ? min(1, segmentElapsed / Double(segment.seconds)) : 0 }
    var totalProgress: Double {
        let done = program.segments.prefix(index).reduce(0) { $0 + $1.seconds }
        return min(1, (Double(done) + segmentElapsed) / Double(max(1, program.totalSeconds)))
    }
    /// Added up each tick at the current segment's effort (METs × body weight × time).
    private(set) var kcal: Double = 0
    var heartRate: Double { WatchLink.shared.isConnected ? WatchLink.shared.metrics.heartRate : 0 }
    var inZone: Bool? {
        guard segment.cadence > 0, cadence > 0 else { return nil }
        let diff = cadence - segment.cadence
        return diff >= -8 && diff <= 12
    }
    var roundText: String {
        let brisk = program.segments.enumerated().filter { $0.element.phase == .brisk }.map(\.offset)
        guard !brisk.isEmpty, let current = brisk.lastIndex(where: { $0 <= index }) else {
            return "\(index + 1) of \(program.segments.count)"
        }
        return "Round \(current + 1) of \(brisk.count)"
    }

    // MARK: Control

    func start() {
        guard !started else { return }
        started = true
        startDate = Date()
        lastTick = Date()
        audio.start()
        UIApplication.shared.isIdleTimerDisabled = true
        if program.tracksSteps && CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: startDate) { [weak self] data, _ in
                guard let data else { return }
                let s = data.numberOfSteps.intValue
                let d = data.distance?.doubleValue ?? 0
                let c = data.currentCadence.map { Int(($0.doubleValue * 60).rounded()) }
                Task { @MainActor in self?.receive(steps: s, distance: d, cadence: c) }
            }
        }
        if useWatch { HealthManager.shared.startWatchWorkout(activity: program.activity, indoor: program.indoor) }
        LiveActivities.start(name: program.name, kind: "walk", state: activityState())
        say(WalkCoach.start(program, name: firstName))
        enterSegment(announce: false)
        loop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                self?.tick()
            }
        }
    }

    func togglePause() {
        paused.toggle()
        lastTick = Date()
        audio.setBeat(beatOn && !paused ? segment.cadence : 0)
        Haptics.tap()
        if paused { say("Paused.") } else { say("Back to it.") }
        LiveActivities.update(activityState())
    }

    func skip() {
        guard !finished else { return }
        advance()
    }

    func finish(save context: ModelContext) {
        guard !finished else { return }
        finished = true
        loop?.cancel()
        pedometer.stopUpdates()
        audio.setBeat(0)
        audio.play(.finish)
        audio.say(program.tracksSteps && program.activity == .walking
                  ? WalkCoach.finish(steps: steps, minutes: Int(elapsed / 60))
                  : "Nice work. \(Int(elapsed / 60)) minutes done.")
        UIApplication.shared.isIdleTimerDisabled = false
        LiveActivities.end()
        Haptics.success()
        celebrate += 1

        guard elapsed >= 60 else { return }
        var data = Walking.load(context)
        data.sessions.append(WalkSession(programID: program.id, name: program.name, minutes: elapsed / 60,
                                         steps: steps, distanceM: distanceM, kcal: kcal))
        let today = Walking.key(Date())
        data.steps[today] = max(data.steps[today] ?? 0, stepsBeforeWalk + steps)
        newBadges = Walking.awardBadges(&data)
        Walking.save(data, context)
        WidgetSync.update(context)
        if useWatch && WatchLink.shared.isConnected {
            WatchLink.shared.endWatchWorkout()
        } else {
            HealthManager.shared.saveWalk(start: startDate, end: Date(), distanceM: distanceM, kcal: kcal,
                                          indoor: program.indoor, name: program.name, activity: program.activity)
        }
        Task { try? await Task.sleep(for: .seconds(4)); self.audio.stop() }
    }

    private(set) var newBadges: [Badge] = []

    func cancel() {
        loop?.cancel()
        pedometer.stopUpdates()
        audio.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        LiveActivities.end()
        if started && useWatch && WatchLink.shared.isConnected { WatchLink.shared.endWatchWorkout() }
    }

    // MARK: Engine

    private func receive(steps s: Int, distance d: Double, cadence c: Int?) {
        steps = s
        distanceM = d
        if let c { cadence = c }
        if steps >= nextMilestone {
            let m = nextMilestone
            nextMilestone += 1000
            audio.play(.milestone)
            if m % 2000 == 0 { say(WalkCoach.stepMilestone(m)) }
        }
        if stepGoal > 0 && stepsBeforeWalk < stepGoal && stepsBeforeWalk + steps >= stepGoal && !announced.contains("goal") {
            announced.insert("goal")
            celebrate += 1
            audio.play(.milestone)
            say(WalkCoach.dailyGoal())
        }
    }

    private func tick() {
        guard !finished else { return }
        let now = Date()
        let dt = now.timeIntervalSince(lastTick)
        lastTick = now
        guard !paused else { return }
        elapsed += dt
        segmentElapsed += dt
        kcal += (segment.met ?? segment.phase.met) * bodyWeightKg * dt / 3600
        let left = Int((Double(segment.seconds) - segmentElapsed).rounded(.up))
        if left != remaining {
            remaining = max(0, left)
            onSecond()
        }
        if !program.isOpenEnded && segmentElapsed >= Double(segment.seconds) { advance() }
        if now.timeIntervalSince(lastActivityUpdate) > 45 { LiveActivities.update(activityState()) }
    }

    private func onSecond() {
        let key = "\(index)-\(remaining)"
        if !program.isOpenEnded && remaining <= 3 && remaining >= 1 && !announced.contains(key) {
            announced.insert(key)
            audio.play(.beep)
        }
        if remaining == 60 && segment.seconds >= 150 && [.brisk, .steady].contains(segment.phase) && !announced.contains(key) {
            announced.insert(key)
            say(WalkCoach.lastMinute())
        }
        if !program.isOpenEnded && totalProgress >= 0.5 && !announced.contains("half") {
            announced.insert("half")
            celebrate += 1
            say(WalkCoach.halfway())
        }
        // Pace feedback roughly every 45 seconds once she's settled into the segment.
        if segment.cadence > 0 && segmentElapsed > 25 && elapsed - lastPaceCheck > 45, let zone = inZone {
            lastPaceCheck = elapsed
            paceChecks += 1
            if !zone {
                say(cadence < segment.cadence ? WalkCoach.paceLow() : ([.brisk, .steady].contains(segment.phase) ? WalkCoach.paceHigh() : WalkCoach.paceHigh()))
            } else if paceChecks % 3 == 0 {
                say(WalkCoach.onPace())
            } else if paceChecks % 4 == 0 {
                say(WalkCoach.encourage())
            }
        } else if segment.cadence == 0 && segment.phase != .free && segmentElapsed > 20 && elapsed - lastPaceCheck > 90 {
            lastPaceCheck = elapsed
            say(WalkCoach.encourage())
        }
    }

    private func advance() {
        if index + 1 >= program.segments.count {
            finishedNaturally = true
            return
        }
        let previous = segment.phase
        index += 1
        enterSegment(announce: true, previous: previous)
    }

    /// Set when the last segment ends; the view saves and shows the summary.
    private(set) var finishedNaturally = false

    private func enterSegment(announce: Bool, previous: WalkPhase? = nil) {
        segmentElapsed = 0
        remaining = segment.seconds
        lastPaceCheck = elapsed
        if announce {
            let harder: Set<WalkPhase> = [.brisk, .move, .steady]
            audio.play(harder.contains(segment.phase) && !(previous.map { harder.contains($0) } ?? false) ? .up : .down)
            Haptics.success()
        }
        audio.setBeat(beatOn ? segment.cadence : 0)
        let line = WalkCoach.segment(segment, metric: metric)
        if announce || index == 0 { if !line.isEmpty { say(line) } }
        LiveActivities.update(activityState())
    }

    private func say(_ text: String) {
        guard !text.isEmpty else { return }
        lastCue = text
        audio.say(text)
    }

    private func activityState() -> WorkoutActivityAttributes.ContentState {
        lastActivityUpdate = Date()
        let ends: Date? = program.isOpenEnded || paused ? nil : Date().addingTimeInterval(Double(remaining))
        let next = nextSegment.map { "Next: \($0.title.lowercased()) \(TimeInterval($0.seconds).clock)" } ?? "Last stretch"
        return .init(phase: paused ? "Paused" : segment.phase.label, phaseKey: segment.phase.rawValue, title: program.name,
                     startedAt: startDate, endsAt: ends, detail: program.isOpenEnded ? "Free walk" : next,
                     steps: steps, progress: totalProgress)
    }
}

// MARK: - Screen

struct WalkSessionView: View {
    @State var model: WalkSessionModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var confirmEnd = false
    @State private var showSummary = false

    var body: some View {
        ZStack {
            model.segment.phase.color.ignoresSafeArea()
                .animation(.easeInOut(duration: 0.9), value: model.segment.phase)
            if showSummary {
                WalkSummaryView(model: model) { dismiss() }
            } else {
                session
            }
            ConfettiView(trigger: model.celebrate).allowsHitTesting(false).ignoresSafeArea()
        }
        .foregroundStyle(.white)
        .statusBarHidden(false)
        .onChange(of: model.finishedNaturally) { _, done in if done { end() } }
        .confirmationDialog("End this walk?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("End and save") { end() }
            Button("Discard", role: .destructive) { model.cancel(); dismiss() }
            Button("Keep walking", role: .cancel) {}
        }
    }

    private func end() {
        model.finish(save: context)
        withAnimation(.snappy) { showSummary = true }
    }

    private var session: some View {
        VStack(spacing: 14) {
            HStack {
                Button { if model.started { confirmEnd = true } else { model.cancel(); dismiss() } } label: {
                    Image(systemName: "xmark").font(.headline).frame(width: 40, height: 40).background(.white.opacity(0.18), in: Circle())
                }
                .accessibilityLabel(model.started ? "End" : "Close")
                Spacer()
                VStack(spacing: 0) {
                    Text(model.program.name).font(.subheadline.weight(.semibold))
                    if !model.program.isOpenEnded { Text(model.roundText).font(.caption).opacity(0.8) }
                }
                Spacer()
                Menu {
                    Toggle("Voice coach", isOn: Binding(get: { model.voiceOn }, set: { model.setVoice($0) }))
                    Toggle("Chimes", isOn: Binding(get: { model.chimesOn }, set: { model.setChimes($0) }))
                    Toggle("Step beat", isOn: Binding(get: { model.beatOn }, set: { model.setBeat($0) }))
                } label: {
                    Image(systemName: "speaker.wave.2.fill").font(.headline).frame(width: 40, height: 40).background(.white.opacity(0.18), in: Circle())
                }
            }
            .padding(.horizontal, 16)

            Text(!model.started ? "READY" : model.paused ? "PAUSED" : model.segment.phase.label.uppercased())
                .font(.subheadline.weight(.bold)).tracking(1.5)
                .contentTransition(.opacity)

            ring

            if !model.program.isOpenEnded && model.program.segments.count > 1 {
                timeline.padding(.horizontal, 18)
                HStack {
                    Text(model.segment.title).font(.caption.weight(.semibold))
                    Spacer()
                    if let next = model.nextSegment {
                        Text("Next: \(next.title.lowercased()) \(TimeInterval(next.seconds).clock)").font(.caption)
                    } else {
                        Text("Final stretch").font(.caption)
                    }
                }
                .opacity(0.85)
                .padding(.horizontal, 18)
            }

            if let mph = model.segment.speedMph {
                HStack(spacing: 10) {
                    chip("speedometer", WalkPrograms.speedText(mph, metric: model.metric))
                    if let incline = model.segment.incline { chip("arrow.up.right", "Incline \(Int(incline))%") }
                }
            } else if model.segment.phase == .move || model.segment.phase == .mindful {
                HStack(spacing: 12) {
                    Image(systemName: model.segment.symbol).font(.system(size: 34))
                    Text(model.segment.cue).font(.subheadline).multilineTextAlignment(.leading)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.horizontal, 16)
            }

            stats

            if !model.lastCue.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "waveform").font(.subheadline)
                    Text(model.lastCue).font(.subheadline).lineLimit(3)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal, 16)
                .transition(.opacity)
                .id(model.lastCue)
            }

            Spacer(minLength: 0)
            controls
        }
        .padding(.vertical, 8)
    }

    private var ring: some View {
        let beat = model.segment.cadence > 0 ? 60.0 / Double(model.segment.cadence) : 1.6
        return ZStack {
            Circle().stroke(.white.opacity(0.22), lineWidth: 12)
            Circle()
                .trim(from: 0, to: model.program.isOpenEnded ? 1 : model.segmentProgress)
                .stroke(.white, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.25), value: model.segmentProgress)
            // Pulses once per step at the target pace, like a visual beat.
            TimelineView(.animation(paused: model.paused)) { tl in
                let t = tl.date.timeIntervalSinceReferenceDate
                let wave = (sin(t * .pi / beat) + 1) / 2
                Circle()
                    .fill(.white.opacity(model.inZone == true ? 0.26 : 0.16))
                    .padding(22)
                    .scaleEffect(0.93 + 0.1 * wave)
            }
            VStack(spacing: 4) {
                Text(model.program.isOpenEnded ? model.elapsed.clock : TimeInterval(model.remaining).clock)
                    .font(.system(size: 52, weight: .semibold, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText())
                if model.segment.cadence > 0 {
                    HStack(spacing: 4) {
                        if let zone = model.inZone {
                            Image(systemName: zone ? "checkmark.circle.fill" : (model.cadence < model.segment.cadence ? "arrow.up.circle.fill" : "arrow.down.circle.fill"))
                        }
                        Text(model.cadence > 0 ? "\(model.cadence) steps/min" : "Finding your pace…")
                    }
                    .font(.footnote.weight(.semibold))
                    Text("Target \(model.segment.cadence)").font(.caption).opacity(0.8)
                } else if model.program.isOpenEnded {
                    Text("\(model.cadence) steps/min").font(.footnote).opacity(0.85)
                }
            }
        }
        .frame(width: 230, height: 230)
    }

    private var timeline: some View {
        GeometryReader { geo in
            let total = Double(model.program.totalSeconds)
            HStack(spacing: 3) {
                let usable = geo.size.width - CGFloat(model.program.segments.count) * 3
                ForEach(Array(model.program.segments.enumerated()), id: \.offset) { i, s in
                    segmentBar(i, s, width: max(4, usable * CGFloat(s.seconds) / CGFloat(max(1, total))))
                }
            }
        }
        .frame(height: 10)
    }

    private func segmentBar(_ i: Int, _ s: WalkSegment, width: CGFloat) -> some View {
        let current = i == model.index
        let fill: Color = i < model.index ? .white : (current ? Color.white.opacity(0.9) : s.phase.color.opacity(0.95))
        let border: Double = current ? 0.9 : 0.35
        let line: CGFloat = current ? 2 : 1
        return Capsule()
            .fill(fill)
            .overlay(Capsule().strokeBorder(Color.white.opacity(border), lineWidth: line))
            .frame(width: width)
    }

    private var stats: some View {
        let dist = model.metric ? model.distanceM / 1000 : model.distanceM / 1609.34
        return LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
            stat("\(model.steps.formatted())", "Steps")
            stat("\(dist.formatted(.number.precision(.fractionLength(2)))) \(model.metric ? "km" : "mi")", "Distance")
            if model.heartRate > 0 {
                stat("\(Int(model.heartRate))", "Heart rate")
            } else {
                stat(model.elapsed.clock, "Time")
            }
            stat("\(Int(model.kcal))", "Calories")
        }
        .padding(.horizontal, 16)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.title3, design: .rounded).weight(.semibold).monospacedDigit()).contentTransition(.numericText())
            Text(label).font(.caption).opacity(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func chip(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(.white.opacity(0.18), in: Capsule())
    }

    @ViewBuilder private var controls: some View {
        if !model.started {
            readyControls
        } else {
            runningControls
        }
    }

    /// Nothing runs until she taps Start.
    private var readyControls: some View {
        VStack(spacing: 14) {
            if HealthManager.shared.isEnabled {
                Toggle(isOn: Binding(get: { model.useWatch }, set: { model.useWatch = $0 })) {
                    Label("Record on Apple Watch", systemImage: "applewatch").font(.subheadline.weight(.semibold))
                }
                .tint(.white.opacity(0.5))
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            Button {
                Haptics.success()
                model.start()
            } label: {
                Label("Start", systemImage: "play.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(model.segment.phase.color)
                    .frame(maxWidth: .infinity, minHeight: 64)
                    .background(.white, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var runningControls: some View {
        HStack(spacing: 34) {
            if !model.program.isOpenEnded {
                Button { model.skip() } label: { Image(systemName: "forward.end.fill").font(.title2) }
                    .accessibilityLabel("Skip to next interval")
            }
            Button { model.togglePause() } label: {
                Image(systemName: model.paused ? "play.fill" : "pause.fill")
                    .font(.title)
                    .foregroundStyle(model.segment.phase.color)
                    .frame(width: 78, height: 78)
                    .background(.white, in: Circle())
            }
            Button { if model.program.isOpenEnded { end() } else { confirmEnd = true } } label: {
                Image(systemName: "stop.fill").font(.title2)
            }
            .accessibilityLabel("End walk")
        }
        .buttonStyle(.plain)
        .padding(.bottom, 8)
    }
}

// MARK: - Summary

struct WalkSummaryView: View {
    let model: WalkSessionModel
    var done: () -> Void
    @State private var shown = false
    @State private var shareImage: Image?

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Image(systemName: "checkmark.seal.fill").font(.system(size: 60)).padding(.top, 30)
                    .symbolEffect(.bounce, value: shown)
                Text("Walk complete").font(.largeTitle.weight(.bold))
                Text(model.program.name).opacity(0.85)
                card(shown).padding(.horizontal, 16)
                if !model.newBadges.isEmpty {
                    VStack(spacing: 10) {
                        Text("New badge\(model.newBadges.count > 1 ? "s" : "")!").font(.headline)
                        HStack(spacing: 16) {
                            ForEach(model.newBadges) { b in BadgeView(badge: b, earned: true, size: 64) }
                        }
                    }
                }
                if let shareImage {
                    ShareLink(item: shareImage, preview: SharePreview("My walk", image: shareImage)) {
                        Label("Share", systemImage: "square.and.arrow.up").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .padding(.horizontal, 16)
                }
                Button(action: done) {
                    Text("Done").font(.headline).foregroundStyle(model.segment.phase.color)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .padding(.horizontal, 16)
            }
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1.2)) { shown = true }
            let renderer = ImageRenderer(content: card(true).frame(width: 360).padding(20).background(model.segment.phase.color).foregroundStyle(.white))
            renderer.scale = 3
            if let ui = renderer.uiImage { shareImage = Image(uiImage: ui) }
        }
    }

    private func card(_ shown: Bool) -> some View {
        let dist = model.metric ? model.distanceM / 1000 : model.distanceM / 1609.34
        return VStack(spacing: 14) {
            HStack {
                big(shown ? Double(model.steps) : 0, "Steps", digits: 0)
                big(shown ? model.elapsed / 60 : 0, "Minutes", digits: 0)
            }
            HStack {
                big(shown ? dist : 0, model.metric ? "Kilometers" : "Miles", digits: 2)
                big(shown ? model.kcal : 0, "Calories", digits: 0)
            }
            Text("Balance").font(.caption.weight(.bold)).opacity(0.7)
        }
        .padding(18)
        .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func big(_ value: Double, _ label: String, digits: Int) -> some View {
        VStack(spacing: 2) {
            Text(value.formatted(.number.precision(.fractionLength(digits))))
                .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(.numericText(value: value))
            Text(label).font(.caption).opacity(0.85)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Confetti

/// A short burst of confetti each time `trigger` changes.
struct ConfettiView: View {
    var trigger: Int
    @State private var pieces: [Piece] = []
    @State private var startedAt = Date.distantPast

    struct Piece {
        let x: Double, vx: Double, vy: Double, spin: Double, size: Double, color: Color, shape: Int
    }

    var body: some View {
        TimelineView(.animation(paused: Date().timeIntervalSince(startedAt) > 3)) { timeline in
            Canvas { ctx, size in
                let t = timeline.date.timeIntervalSince(startedAt)
                guard t < 3 else { return }
                for p in pieces {
                    let x = p.x * size.width + p.vx * t * 60
                    let y = size.height * 0.35 + p.vy * t * 60 + 220 * t * t
                    var c = ctx
                    c.opacity = max(0, 1 - t / 3)
                    c.translateBy(x: x, y: y)
                    c.rotate(by: .degrees(p.spin * t * 200))
                    let rect = CGRect(x: -p.size / 2, y: -p.size / 4, width: p.size, height: p.size / 2)
                    c.fill(p.shape == 0 ? Path(rect) : Path(ellipseIn: rect), with: .color(p.color))
                }
            }
        }
        .onChange(of: trigger) { _, _ in
            let colors: [Color] = [.white, .yellow, .orange, .pink, .mint, .cyan]
            pieces = (0..<80).map { _ in
                Piece(x: .random(in: 0.2...0.8), vx: .random(in: -4...4), vy: .random(in: -9 ... -3),
                      spin: .random(in: -2...2), size: .random(in: 7...13), color: colors.randomElement()!, shape: Int.random(in: 0...1))
            }
            startedAt = Date()
        }
    }
}
