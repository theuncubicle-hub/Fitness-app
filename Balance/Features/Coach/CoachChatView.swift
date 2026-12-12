import AVFoundation
import Speech
import SwiftData
import SwiftUI

/// Chat with her coach. On the Coach tab it shows the coach's portrait; from other screens it opens as a sheet.
struct CoachChatView: View {
    @Bindable var profile: UserProfile
    var focus: ExerciseInfo? = nil
    var starter: String? = nil
    /// What she's doing with the focus exercise right now (sets, reps, each side).
    var detail: String? = nil
    /// Shown as the Coach tab (no Close button, portrait header).
    var asTab = false
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \CoachMemory.createdAt) private var memories: [CoachMemory]
    @Query(sort: \ChatEntry.date) private var history: [ChatEntry]
    @Query(filter: #Predicate<Workout> { $0.endedAt == nil }, sort: \Workout.startedAt, order: .reverse)
    private var activeWorkouts: [Workout]
    @Environment(WorkoutPresenter.self) private var presenter: WorkoutPresenter?
    @State private var confirmClear = false
    @State private var chat = CoachChat()
    @State private var draft = ""
    @State private var speech = SpeechInput()
    @State private var saving: CoachWorkoutDraft?
    @State private var buildingDraft: UUID?
    @State private var showStyle = false
    @State private var showHub = false
    @State private var immersive = false
    @State private var rated: Set<UUID> = []
    @FocusState private var typing: Bool
    private let settings = CoachSettings.shared

    private var persona: CoachPersona { settings.persona }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if focus == nil { portraitHeader }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if let note = chat.status.explanation {
                                Label(note + " You'll get \(persona.name)'s built-in tips instead.", systemImage: "info.circle")
                                    .font(.footnote).foregroundStyle(.secondary).card(padding: 12)
                            }
                            if chat.messages.isEmpty { emptyState }
                            ForEach(Array(chat.messages.enumerated()), id: \.element.id) { i, m in
                                if i == 0 || !Calendar.current.isDate(chat.messages[i - 1].date, inSameDayAs: m.date) {
                                    dayDivider(m.date)
                                }
                                message(m).id(m.id)
                            }
                            if chat.isThinking { ThinkingDots(name: persona.name).id("thinking") }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(Metrics.gutter)
                        .contentShape(Rectangle())
                        .onTapGesture { typing = false }
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .defaultScrollAnchor(.bottom)
                    .onChange(of: chat.messages.count) { _, _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                        speakLatest()
                    }
                    .onChange(of: chat.isThinking) { _, _ in withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                    .onChange(of: typing) { _, isTyping in
                        guard isTyping else { return }
                        // Keep the latest reply visible above the keyboard.
                        Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation { proxy.scrollTo("bottom", anchor: .bottom) } }
                    }
                }
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: 8) {
                    inputBar
                    // On the Coach tab the running-workout bar sits under the Ask box instead of covering it.
                    if asTab, let workout = activeWorkouts.first, workout.clockStarted, let presenter, !presenter.isPresented {
                        ActiveWorkoutBar(workout: workout) { presenter.isPresented = true }
                            .padding(.horizontal, 12)
                            .padding(.bottom, 4)
                    }
                }
            }
            .navigationTitle(focus?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(asTab ? .hidden : .visible, for: .navigationBar)
            .toolbar {
                if !asTab { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
            .sheet(item: $saving) { d in SaveCoachWorkoutView(draft: d, profile: profile) }
            .sheet(isPresented: $showStyle) { CoachStyleView(profile: profile) }
            .sheet(isPresented: $showHub) { CoachView(profile: profile, inSheet: true) }
            .confirmationDialog("Clear your conversation with \(persona.name)?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear conversation", role: .destructive) { clearConversation() }
            } message: { Text("This removes the chat history on this iPhone. What \(persona.name) remembers about you stays (manage it in Coach style).") }
            .fullScreenCover(isPresented: $immersive) {
                CoachImmersiveView(persona: persona, chat: chat, speech: speech) { text in send(text) }
            }
        }
        .task { await setUp() }
        .onChange(of: memories.count) { _, _ in chat.memories = memories.map(\.text) }
        .onChange(of: settings.coachRaw) { _, _ in Task { await setUp(force: true) } }
        .onDisappear { CoachVoice.shared.stop(); speech.stop() }
    }

    // MARK: Header

    private var portraitHeader: some View {
        ZStack(alignment: .topLeading) {
            persona.tint
            HStack {
                Spacer()
                Image(persona.waistUp).resizable().scaledToFit()
                    .frame(height: chat.messages.isEmpty ? 230 : 150, alignment: .top)
                    .offset(y: 10)
                    .accessibilityHidden(true)
                Spacer().frame(width: 8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(persona.name).font(.title2.weight(.bold))
                Text("Fictional AI coach · on your iPhone").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if asTab {
                    Button { showHub = true } label: {
                        Label("Plan and tips", systemImage: "list.bullet.rectangle").font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12).frame(minHeight: 36)
                            .background(.regularMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
            VStack(spacing: 8) {
                Spacer().frame(height: 0)
                headerButton(settings.speaksReplies ? "speaker.wave.2.fill" : "speaker.slash", label: settings.speaksReplies ? "Mute voice" : "Speak replies") {
                    settings.speaksReplies.toggle()
                    if !settings.speaksReplies { CoachVoice.shared.stop() }
                }
                Menu {
                    Button { showStyle = true } label: { Label("Coach style and memory", systemImage: "slider.horizontal.3") }
                    if !chat.messages.isEmpty {
                        Button(role: .destructive) { confirmClear = true } label: { Label("Clear conversation", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        .frame(width: 40, height: 40).background(.regularMaterial, in: Circle())
                }
                .accessibilityLabel("More options")
                headerButton("arrow.up.left.and.arrow.down.right", label: "Full screen") { immersive = true }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(height: chat.messages.isEmpty ? 230 : 150)
        .clipped()
        .animation(.snappy, value: chat.messages.isEmpty)
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                .frame(width: 40, height: 40).background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(focus.map { "Ask anything about \($0.name): setup, weight, form or swaps." } ?? persona.greeting)
                .font(.subheadline).foregroundStyle(.secondary)
            FlowLayout(spacing: 8) {
                ForEach(quickQuestions, id: \.self) { q in
                    Button { send(q) } label: {
                        Text(q).font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
                            .foregroundStyle(Color.primary)
                            .background(Color.card, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 4)
    }

    private var quickQuestions: [String] {
        if focus != nil { return ["How do I set this up?", "What weight should I use?", "What can I do instead?"] }
        return ["What's my workout today?", "Build me a 15-minute core workout", "What should I eat tonight?", "I'm sore. Should I still work out?"]
    }

    // MARK: Messages

    @ViewBuilder
    private func message(_ m: ChatMessage) -> some View {
        if m.fromUser {
            HStack {
                Spacer(minLength: 40)
                Text(m.text).font(.subheadline).textSelection(.enabled)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .foregroundStyle(.white)
                    .background(Color.brand, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                Image(persona.headshot).resizable().scaledToFill()
                    .frame(width: 30, height: 30).clipShape(Circle())
                    .background(persona.tint, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    CoachText(text: m.text)
                    if m.fromRules {
                        Text("From \(persona.name)'s built-in tips (not AI)").font(.caption2).foregroundStyle(.secondary)
                    }
                    if m.offersSave { saveOffer(m) }
                    if let fact = m.memoryOffer { memoryOffer(fact, messageID: m.id) }
                    if !m.fromRules { feedback(m) }
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                Spacer(minLength: 16)
            }
        }
    }

    private func saveOffer(_ m: ChatMessage) -> some View {
        HStack(spacing: 10) {
            Text("Want me to add this as a workout?").font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
            Spacer(minLength: 4)
            Button {
                buildingDraft = m.id
                Task {
                    let d = await CoachWorkoutDraft.make(from: m.text, question: m.question)
                    buildingDraft = nil
                    saving = d
                }
            } label: {
                if buildingDraft == m.id { ProgressView().tint(.white).frame(width: 60) } else { Text("Save it").fontWeight(.bold) }
            }
            .font(.subheadline)
            .padding(.horizontal, 14).frame(minHeight: 40)
            .foregroundStyle(.white).background(Color.brand, in: Capsule())
            .buttonStyle(.plain)
            .disabled(buildingDraft != nil)
        }
        .padding(10)
        .background(Color.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func memoryOffer(_ fact: String, messageID: UUID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Remember this? “\(fact)”", systemImage: "brain").font(.subheadline)
            HStack(spacing: 8) {
                Button("Remember") {
                    context.insert(CoachMemory(text: fact))
                    try? context.save()
                    clearOffer(messageID)
                    Haptics.success()
                }
                .buttonStyle(.soft)
                Button("No thanks") { clearOffer(messageID) }.font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(10)
        .background(Color.cardRaised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func clearOffer(_ id: UUID) {
        if let i = chat.messages.firstIndex(where: { $0.id == id }) { chat.messages[i].memoryOffer = nil }
    }

    private func feedback(_ m: ChatMessage) -> some View {
        HStack(spacing: 14) {
            if rated.contains(m.id) {
                Text("Thanks for the feedback").font(.caption).foregroundStyle(.secondary)
            } else {
                Text("Helpful?").font(.caption).foregroundStyle(.secondary)
                Button { rate(m, helpful: true) } label: { Image(systemName: "hand.thumbsup") }.accessibilityLabel("Helpful")
                Button { rate(m, helpful: false) } label: { Image(systemName: "hand.thumbsdown") }.accessibilityLabel("Not helpful")
            }
            Spacer()
            Button { CoachVoice.shared.speak(m.text, as: persona) } label: { Image(systemName: "speaker.wave.2") }
                .accessibilityLabel("Read aloud")
        }
        .font(.caption).foregroundStyle(.secondary).buttonStyle(.plain)
    }

    private func rate(_ m: ChatMessage, helpful: Bool) {
        rated.insert(m.id)
        let key = helpful ? "coachHelpful" : "coachNotHelpful"
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: key) + 1, forKey: key)
    }

    // MARK: Input

    private var inputBar: some View {
        HStack(spacing: 8) {
            if typing {
                Button { typing = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                        .frame(width: 40, height: 40).background(Color.card, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide keyboard")
                .transition(.scale.combined(with: .opacity))
            }
            TextField(speech.isListening ? "Listening…" : "Ask \(persona.name)", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($typing)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color.card, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            if draft.trimmingCharacters(in: .whitespaces).isEmpty {
                Button {
                    Task { await speech.toggle { draft = $0 } }
                } label: {
                    Image(systemName: speech.isListening ? "stop.fill" : "mic.fill").font(.headline).foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .background(speech.isListening ? Color.red : Color.brand, in: Circle())
                }
                .accessibilityLabel(speech.isListening ? "Stop listening" : "Talk to \(persona.name)")
            } else {
                Button { let text = draft; draft = ""; speech.stop(); typing = false; send(text) } label: {
                    Image(systemName: "arrow.up").font(.headline).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(Color.brand, in: Circle())
                }
                .disabled(chat.isThinking)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .animation(.snappy, value: typing)
        .background(.bar)
        .overlay(alignment: .top) {
            if let error = speech.error {
                Text(error).font(.caption).foregroundStyle(.secondary).padding(8)
                    .background(Color.card, in: Capsule()).offset(y: -36)
            }
        }
    }

    private func dayDivider(_ date: Date) -> some View {
        let cal = Calendar.current
        let label = cal.isDateInToday(date) ? "Today" : cal.isDateInYesterday(date) ? "Yesterday" : date.formatted(.dateTime.weekday(.wide).month().day())
        return Text(label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color.card, in: Capsule())
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
    }

    private func clearConversation() {
        CoachVoice.shared.stop()
        history.forEach(context.delete)
        try? context.save()
        chat.clear()
    }

    private func send(_ text: String) {
        Task { await chat.send(text) }
    }

    private func speakLatest() {
        guard settings.speaksReplies, let last = chat.messages.last, !last.fromUser else { return }
        CoachVoice.shared.speak(last.text, as: persona)
    }

    private func setUp(force: Bool = false) async {
        guard force || !chat.isConfigured else { return }
        let input = Coach.input(profile: profile, context: context)
        let plan = Coach.plan(in: context)
        let targets = DailyTargets.make(profile: profile, currentWeightKg: weights.first?.kg)
        let start = Date().startOfDay
        let end = start.adding(days: 1)
        let food = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.day >= start && $0.day < end }))) ?? []
        let eaten = food.reduce(0) { $0 + $1.kcal }
        let protein = food.reduce(0) { $0 + $1.protein }
        let mealsLeft = Meal.allCases.filter { m in m != .snacks && !food.contains { $0.meal == m } }.count
        let suggestions = NutritionCoach.suggestions(remainingKcal: Double(targets.calories) - eaten, proteinLeft: Double(targets.proteinG) - protein,
                                                     meal: Meal.now, mealsLeft: max(1, mealsLeft), assessment: input.assessment).items
        if focus == nil {
            chat.load(history.suffix(200).map(\.message))
            let ctx = context
            chat.persist = { m in ctx.insert(ChatEntry(m)); try? ctx.save() }
        }
        chat.configure(context: CoachContext.summary(profile: profile, input: input, plan: plan, targets: targets,
                                                 eatenKcal: eaten, eatenProtein: protein, focusExercise: focus))
        chat.focusNote = focus.map { CoachContext.focusNote($0, detail: detail) } ?? ""
        chat.assessment = profile.assessment
        chat.memories = memories.map(\.text)
        chat.style = settings.styleInstructions(name: profile.name)
        let focusExercise = focus
        chat.fallback = { question in
            CoachContext.fallbackAnswer(question, input: input, plan: plan, focus: focusExercise, suggestions: suggestions)
        }
        if let starter, !force { await chat.send(starter) }
    }
}

/// Coach replies with headings, bold and lists shown properly instead of raw ### and ** marks.
struct CoachText: View {
    let text: String

    private enum Line: Hashable { case heading(String), bullet(String), numbered(String, String), body(String), gap }

    private var lines: [Line] {
        var out: [Line] = []
        for raw in text.components(separatedBy: "\n") {
            let t = raw.trimmingCharacters(in: .whitespaces)
            if t.isEmpty { if out.last != .gap { out.append(.gap) }; continue }
            if t.hasPrefix("#") {
                out.append(.heading(t.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
            } else if t.hasPrefix("- ") || t.hasPrefix("* ") || t.hasPrefix("• ") {
                out.append(.bullet(String(t.dropFirst(2))))
            } else if let r = t.range(of: #"^\d+[\.\)]\s+"#, options: .regularExpression) {
                out.append(.numbered(String(t[r]).trimmingCharacters(in: .whitespaces), String(t[r.upperBound...])))
            } else {
                out.append(.body(t))
            }
        }
        while out.last == .gap { out.removeLast() }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                switch line {
                case .heading(let s): inline(s).font(.subheadline.weight(.bold)).padding(.top, 4)
                case .bullet(let s):
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Color.brand).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                        inline(s).font(.subheadline)
                    }
                    .padding(.leading, 6)
                case .numbered(let n, let s):
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(n).font(.subheadline.weight(.semibold)).foregroundStyle(Color.brand)
                        inline(s).font(.subheadline)
                    }
                case .body(let s): inline(s).font(.subheadline)
                case .gap: Color.clear.frame(height: 4)
                }
            }
        }
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func inline(_ s: String) -> Text {
        if let a = try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return Text(a)
        }
        return Text(s)
    }
}

/// Tap to talk: on-device speech recognition only, nothing recorded or sent anywhere.
@MainActor
@Observable
final class SpeechInput {
    var isListening = false
    var error: String?
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    func toggle(onText: @escaping (String) -> Void) async {
        if isListening { stop(); return }
        error = nil
        let speechOK = await withCheckedContinuation { c in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0 == .authorized) }
        }
        let micOK = await AVAudioApplication.requestRecordPermission()
        guard speechOK, micOK else { error = "Allow the microphone and speech in Settings to talk to your coach."; return }
        guard let recognizer, recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            error = "Voice input needs on-device speech on this iPhone. You can still type."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.duckOthers, .defaultToSpeaker])
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            let request = SFSpeechAudioBufferRecognitionRequest()
            request.requiresOnDeviceRecognition = true
            request.shouldReportPartialResults = true
            self.request = request
            let input = engine.inputNode
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
                request.append(buffer)
            }
            engine.prepare()
            try engine.start()
            isListening = true
            task = recognizer.recognitionTask(with: request) { [weak self] result, err in
                Task { @MainActor in
                    if let result { onText(result.bestTranscription.formattedString) }
                    if err != nil || result?.isFinal == true { self?.stop() }
                }
            }
        } catch {
            self.error = "Couldn't start the microphone."
            stop()
        }
    }

    func stop() {
        guard isListening || task != nil else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Full-screen coach: big portrait, a fresh start each time it opens, and the mic. Everything said here
/// is also saved in the regular chat history.
struct CoachImmersiveView: View {
    let persona: CoachPersona
    let chat: CoachChat
    let speech: SpeechInput
    var send: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var heard = ""
    @State private var glow = false
    @State private var startCount = -1

    private var latestReply: ChatMessage? {
        guard startCount >= 0, chat.messages.count > startCount else { return nil }
        return chat.messages.suffix(chat.messages.count - startCount).last(where: { !$0.fromUser })
    }

    var body: some View {
        ZStack {
            persona.tint.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text(persona.name).font(.title2.weight(.bold))
                    Spacer()
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
                .padding()
                Image(persona.waistUp).resizable().scaledToFit()
                    .frame(maxHeight: latestReply == nil && !chat.isThinking ? 380 : 260)
                    .scaleEffect(glow ? 1.01 : 1)
                    .shadow(color: persona.accent.opacity(chat.isThinking ? 0.5 : 0), radius: 30)
                    .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: glow)
                    .animation(.snappy, value: latestReply?.id)
                    .accessibilityHidden(true)
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if chat.isThinking {
                            ThinkingDots(name: persona.name)
                        } else if let reply = latestReply {
                            CoachText(text: reply.text)
                        } else {
                            Text("What can I help with?").font(.title3.weight(.bold))
                            Text("Ask out loud or type on the Coach tab. Your chat history stays saved there.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            FlowLayout(spacing: 8) {
                                ForEach(["What's my workout today?", "What should I eat?", "Swap an exercise"], id: \.self) { q in
                                    Button { send(q) } label: {
                                        Text(q).font(.subheadline.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
                                            .foregroundStyle(Color.primary)
                                            .overlay(Capsule().stroke(Color.secondary.opacity(0.35)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                    .background(Color.card.opacity(0.95), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .padding(.horizontal, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: .infinity, alignment: .top)
                VStack(spacing: 6) {
                    if !heard.isEmpty { Text(heard).font(.footnote).foregroundStyle(.secondary).lineLimit(2).padding(.horizontal) }
                    Button {
                        if speech.isListening {
                            speech.stop()
                            if !heard.isEmpty { send(heard); heard = "" }
                        } else {
                            Task { await speech.toggle { heard = $0 } }
                        }
                    } label: {
                        Image(systemName: speech.isListening ? "stop.fill" : "mic.fill").font(.title2).foregroundStyle(.white)
                            .frame(width: 72, height: 72).background(speech.isListening ? Color.red : persona.accent, in: Circle())
                    }
                    .accessibilityLabel(speech.isListening ? "Stop and send" : "Talk to \(persona.name)")
                    Text(speech.isListening ? "Tap to send" : "Tap to talk").font(.caption).foregroundStyle(.secondary)
                    if let e = speech.error { Text(e).font(.caption).foregroundStyle(.secondary) }
                }
                .padding(.vertical, 14)
            }
        }
        .onAppear {
            glow = true
            if startCount < 0 { startCount = chat.messages.count }
        }
    }
}

/// "Alex is thinking…" with three softly bouncing dots, in a small chat bubble.
struct ThinkingDots: View {
    let name: String
    @State private var phase = 0

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Color.secondary)
                        .frame(width: 7, height: 7)
                        .opacity(phase == i ? 1 : 0.35)
                        .offset(y: phase == i ? -2 : 0)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Color.card, in: Capsule())
            Text("\(name) is thinking…").font(.footnote).foregroundStyle(.secondary)
        }
        .animation(.easeInOut(duration: 0.25), value: phase)
        .accessibilityElement(children: .combine)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(350))
                phase = (phase + 1) % 3
            }
        }
    }
}
