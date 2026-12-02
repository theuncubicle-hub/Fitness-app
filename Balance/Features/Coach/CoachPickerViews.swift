import SwiftData
import AVFoundation
import SwiftUI

/// "Meet your coach": a recommended coach with the reason, plus all six to browse.
struct CoachPickerView: View {
    @Bindable var profile: UserProfile
    /// Shown during first setup (no Cancel).
    var firstTime = false
    var onDone: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var viewing: CoachID?
    @State private var confirmSwitch: CoachID?
    private let settings = CoachSettings.shared

    var body: some View {
        let rec = CoachMatcher.recommend(profile.assessment)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Meet your coach").font(.largeTitle.weight(.bold))
                        Text("Based on your goals and how you like to be coached. You can switch anytime.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    recommended(rec.coach, reason: rec.reason)
                    Text("OR BROWSE ALL SIX").font(.caption.weight(.bold)).foregroundStyle(.secondary).padding(.top, 4)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                        ForEach(CoachID.allCases) { c in
                            Button { viewing = c } label: { tile(c.persona, current: settings.hasChosen && settings.coach == c) }
                                .buttonStyle(.plain)
                        }
                    }
                    disclosure
                }
                .padding(Metrics.gutter)
                .padding(.bottom, 20)
            }
            .screenBackground()
            .toolbar {
                if !firstTime { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            }
            .sheet(item: $viewing) { c in
                CoachProfileView(persona: c.persona) { choose(c) }
            }
            .confirmationDialog(confirmSwitch.map { "Switch to \($0.persona.name)?" } ?? "", isPresented: Binding(get: { confirmSwitch != nil }, set: { if !$0 { confirmSwitch = nil } }), titleVisibility: .visible) {
                if let c = confirmSwitch {
                    Button("Switch to \(c.persona.name)") { apply(c) }
                }
            } message: {
                Text("Your goals, history, plan and memory stay the same. Only your coach's voice and style change.")
            }
        }
    }

    private func recommended(_ c: CoachID, reason: String) -> some View {
        let p = c.persona
        return HStack(alignment: .top, spacing: 12) {
            Image(p.fullBody).resizable().scaledToFit()
                .frame(width: 104, height: 190)
                .background(p.tint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("RECOMMENDED FOR YOU").font(.caption2.weight(.bold)).foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 4).background(Color.brand, in: RoundedRectangle(cornerRadius: 8))
                Text(p.name).font(.title2.weight(.bold))
                Text(p.title).font(.subheadline.weight(.semibold)).foregroundStyle(p.accent)
                Text(reason).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    Button { CoachVoice.shared.speak(p.greeting, as: p) } label: {
                        Label("Hear", systemImage: "speaker.wave.2.fill").font(.footnote.weight(.semibold))
                    }
                    .buttonStyle(.soft)
                    Button("Choose") { choose(c) }.buttonStyle(.soft)
                }
            }
        }
        .card()
        .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous).stroke(Color.brand, lineWidth: 2))
    }

    private func tile(_ p: CoachPersona, current: Bool) -> some View {
        VStack(spacing: 4) {
            Image(p.fullBody).resizable().scaledToFit().frame(height: 120)
                .frame(maxWidth: .infinity).background(p.tint, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(p.name).font(.subheadline.weight(.bold))
            Text(p.title.replacingOccurrences(of: "The ", with: "").replacingOccurrences(of: " Coach", with: ""))
                .font(.caption).foregroundStyle(.secondary)
            if current { Text("Your coach").font(.caption2.weight(.bold)).foregroundStyle(Color.brand) }
        }
        .padding(8)
        .background(Color.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var disclosure: some View {
        Label("Balance coaches are fictional characters powered by AI on your iPhone. They give general wellness guidance, not medical advice.",
              systemImage: "info.circle")
            .font(.footnote).foregroundStyle(.secondary).card(padding: 12)
    }

    private func choose(_ c: CoachID) {
        viewing = nil
        if settings.hasChosen && settings.coach != c { confirmSwitch = c } else { apply(c) }
    }

    private func apply(_ c: CoachID) {
        settings.coach = c
        Haptics.success()
        onDone()
        dismiss()
    }
}

/// One coach: portrait, motto, focus, a sample reply and a voice sample.
struct CoachProfileView: View {
    let persona: CoachPersona
    var choose: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ZStack(alignment: .bottomLeading) {
                        persona.tint
                        Image(persona.waistUp).resizable().scaledToFit().frame(maxWidth: .infinity).padding(.top, 10)
                            .accessibilityHidden(true)
                        Text("Fictional AI coach").font(.caption.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 5)
                            .background(.regularMaterial, in: Capsule()).padding(12)
                    }
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    HStack(alignment: .firstTextBaseline) {
                        Text(persona.name).font(.largeTitle.weight(.bold))
                        Text(persona.title).font(.subheadline.weight(.semibold)).foregroundStyle(persona.accent)
                    }
                    Text("“\(persona.motto)”").font(.headline.italic())
                    Text(persona.bio).font(.subheadline).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(persona.focus, id: \.self) { f in
                            Text(f).font(.caption.weight(.semibold)).foregroundStyle(persona.accent)
                                .padding(.horizontal, 10).padding(.vertical, 6).background(persona.tint, in: Capsule())
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("SAMPLE REPLY").font(.caption.weight(.bold)).foregroundStyle(.secondary)
                        Text("“\(persona.sampleReply)”").font(.subheadline)
                        Button { CoachVoice.shared.speak(persona.sampleReply, as: persona) } label: {
                            Label("Play voice sample", systemImage: "speaker.wave.2.fill")
                        }
                        .buttonStyle(.soft)
                    }
                    .card()
                    Text("Switching coaches later keeps all your goals, history and memory.").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(Metrics.gutter)
                .padding(.bottom, 90)
            }
            .screenBackground()
            .safeAreaInset(edge: .bottom) {
                Button("Choose \(persona.name)") { choose() }.buttonStyle(.primary).padding(.horizontal, Metrics.gutter).padding(.bottom, 8)
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Back") { CoachVoice.shared.stop(); dismiss() } } }
        }
    }
}

/// How the coach talks to her, and what the coach remembers.
struct CoachStyleView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CoachMemory.createdAt, order: .reverse) private var memories: [CoachMemory]
    @State private var picker = false
    @State private var adding = ""
    @State private var editing: CoachMemory?
    @State private var confirmClear = false
    @State private var voiceRefresh = 0
    @AppStorage(CoachGreeting.enabledKey) private var greetOnOpen = true
    @Bindable private var settings = CoachSettings.shared

    var body: some View {
        let p = settings.persona
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(p.headshot).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(Circle())
                            .background(p.tint, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Your coach: \(p.name)").font(.headline)
                            Button("Switch coach") { picker = true }.font(.subheadline)
                        }
                    }
                    slider("Humor", "Serious", "Playful", $settings.humor)
                    slider("Intensity", "Gentle", "Push me", $settings.intensity)
                    slider("Accountability", "Gentle nudges", "Direct", $settings.accountability)
                    TextField("What should \(p.name) call you?", text: Binding(get: { settings.callMe.isEmpty ? profile.name : settings.callMe },
                                                                          set: { settings.callMe = $0; profile.name = $0 }))
                    Toggle("Greet me when I open the app", isOn: $greetOnOpen)
                } footer: {
                    Text("\(p.name) calls you by this name. The style settings fine-tune the tone; personality and safety rules stay the same.")
                }

                Section {
                    Toggle("Read replies aloud", isOn: $settings.speaksReplies)
                    NavigationLink {
                        CoachVoicePickerView(persona: p) { voiceRefresh += 1 }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(p.name)\u{2019}s voice")
                            Text("iPhone voice: \(CoachVoice.shared.label(for: p))").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if CoachVoice.shared.pickedVoiceMissing(for: p.id) {
                        Label("The voice you picked for \(p.name) was removed from this iPhone, so \(p.name) is using the automatic pick for now.", systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                    Button { CoachVoice.shared.speak(p.greeting, as: p) } label: {
                        Label("Hear \(p.name)", systemImage: "speaker.wave.2")
                    }
                } header: {
                    Text("Voice")
                }
                .id(voiceRefresh)

                Section {
                    ForEach(CoachID.allCases.map(\.persona), id: \.id) { c in
                        HStack {
                            Text(c.name).fontWeight(.semibold)
                            Spacer()
                            Text(CoachVoice.shared.label(for: c)).foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                } header: {
                    Text("All coaches")
                } footer: {
                    Text("Want better voices? Open Settings, search \u{201C}Voices,\u{201D} tap English, and download any voice marked Enhanced or Premium.")
                }
                .id("all-\(voiceRefresh)")

                Section {
                    ForEach(memories) { m in
                        Button { editing = m } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.text).foregroundStyle(.primary)
                                Text("You approved · \(m.createdAt.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { idx in idx.map { memories[$0] }.forEach(context.delete) }
                    HStack {
                        TextField("Add something to remember", text: $adding)
                        Button("Add") {
                            let t = adding.trimmingCharacters(in: .whitespaces)
                            guard !t.isEmpty else { return }
                            context.insert(CoachMemory(text: t))
                            adding = ""
                        }
                        .disabled(adding.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    if !memories.isEmpty {
                        Button("Clear all memory", role: .destructive) { confirmClear = true }
                    }
                } header: {
                    Text("What \(p.name) remembers")
                } footer: {
                    Text("Only facts you approve are saved, and only on this iPhone. Swipe to delete one.")
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Coach style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.semibold) } }
            .sheet(isPresented: $picker) { CoachPickerView(profile: profile) }
            .sheet(item: $editing) { m in MemoryEditView(memory: m) }
            .onAppear { CoachVoice.shared.resetCache(); voiceRefresh += 1 }
            .confirmationDialog("Clear everything \(p.name) remembers?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear all memory", role: .destructive) { memories.forEach(context.delete) }
            } message: { Text("This can't be undone.") }
        }
    }

    private func slider(_ title: String, _ low: String, _ high: String, _ value: Binding<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Slider(value: value, in: 0...1)
            HStack { Text(low); Spacer(); Text(high) }.font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

struct MemoryEditView: View {
    @Bindable var memory: CoachMemory
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form { TextField("Fact", text: $memory.text, axis: .vertical) }
                .navigationTitle("Edit memory")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

/// Saves a workout the coach suggested: to My workouts, and optionally into this week.
struct SaveCoachWorkoutView: View {
    @State var draft: CoachWorkoutDraft
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Choice = .extra
    @State private var replaceDayID: String?
    @State private var saved = false

    enum Choice: String, CaseIterable, Identifiable {
        case extra, replace, saveOnly
        var id: String { rawValue }
        var title: String {
            switch self {
            case .extra: return "Add as an extra this week"
            case .replace: return "Replace a plan day this week"
            case .saveOnly: return "Just save it"
            }
        }
        var detail: String {
            switch self {
            case .extra: return "Keeps your plan workouts as they are"
            case .replace: return "Swaps one plan workout for this, this week only"
            case .saveOnly: return "Start it from My workouts anytime"
            }
        }
    }

    var body: some View {
        let plan = Coach.plan(in: context)
        NavigationStack {
            List {
                Section {
                    TextField("Name", text: $draft.name).font(.headline)
                } header: { Text("Name") }
                Section {
                    ForEach($draft.items) { $item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.exerciseID.flatMap { ExerciseLibrary.shared.exercise($0)?.name } ?? item.name)
                                if item.exerciseID == nil {
                                    Text("Saved as your own exercise").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Stepper(value: $item.sets, in: 1...10) { Text(item.summary).font(.subheadline).foregroundStyle(.secondary) }
                                .fixedSize()
                        }
                    }
                    .onDelete { draft.items.remove(atOffsets: $0) }
                } header: {
                    Text("\(draft.items.count) moves · about \(draft.minutes) min")
                } footer: {
                    Text("Matched to the exercise library where possible. Swipe to remove a move.")
                }
                Section("Saved to My workouts. Also add it to this week?") {
                    ForEach(Choice.allCases) { c in
                        Button { choice = c } label: {
                            HStack(spacing: 12) {
                                Image(systemName: choice == c ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(choice == c ? Color.brand : Color.secondary).font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.title).foregroundStyle(.primary)
                                    Text(c.detail).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    if choice == .replace, let plan {
                        Picker("Which workout?", selection: $replaceDayID) {
                            Text("Pick one").tag(String?.none)
                            ForEach(plan.days.filter { !$0.isActive }) { d in Text(d.name).tag(Optional(d.id)) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Save as a workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.fontWeight(.semibold)
                        .disabled(draft.items.isEmpty || (choice == .replace && replaceDayID == nil))
                }
            }
            .onAppear { if replaceDayID == nil { replaceDayID = plan?.nextDay?.id } }
        }
    }

    private func save() {
        let routine = draft.save(in: context)
        switch choice {
        case .extra: WeekAdditions.add(.init(weekStart: WeekAdditions.weekStart, routineID: routine.id, replacesDayID: nil))
        case .replace: WeekAdditions.add(.init(weekStart: WeekAdditions.weekStart, routineID: routine.id, replacesDayID: replaceDayID))
        case .saveOnly: break
        }
        Haptics.success()
        dismiss()
    }
}


/// Pick which installed iPhone voice a coach speaks with. Each row can be previewed first.
struct CoachVoicePickerView: View {
    let persona: CoachPersona
    var onSave: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var selected: String? = nil
    @State private var loaded = false
    @State private var matching: [VoiceRow] = []
    @State private var others: [VoiceRow] = []
    @State private var autoLabel = ""

    private let auto = "automatic"

    /// Everything a row shows, worked out once when the screen opens so scrolling stays smooth.
    struct VoiceRow: Identifiable {
        let id: String
        let label: String
        let usedBy: String
        let voice: AVSpeechSynthesisVoice
    }

    var body: some View {
        List {
            Section {
                Text("Voices installed on this iPhone. Tap \u{25B6} to hear \(persona.name)\u{2019}s greeting in that voice.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button { selected = auto } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Automatic (best available)").foregroundStyle(.primary)
                            Text("Right now: \(autoLabel)").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if selected == auto { Image(systemName: "checkmark").foregroundStyle(Color.brand).fontWeight(.semibold) }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if !loaded {
                Section { HStack { Spacer(); ProgressView(); Spacer() } }
            }
            if !matching.isEmpty {
                Section(persona.female ? "Female voices \u{00B7} best first" : "Male voices \u{00B7} best first") {
                    ForEach(matching) { row($0) }
                }
            }
            if !others.isEmpty {
                Section {
                    ForEach(others) { row($0) }
                } header: { Text("Other voices") } footer: { Text("Any voice can be used. Two coaches can share one.") }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("\(persona.name)\u{2019}s voice")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    CoachVoice.shared.setVoice(selected == auto ? nil : selected, for: persona.id)
                    CoachVoice.shared.stop()
                    onSave()
                    dismiss()
                }.fontWeight(.semibold)
            }
        }
        .task { load() }
        .onDisappear { CoachVoice.shared.stop() }
    }

    private func load() {
        guard !loaded else { return }
        let cv = CoachVoice.shared
        let voices = cv.installedVoices()
        var users: [String: [String]] = [:]
        for c in CoachID.allCases.map(\.persona) where c.id != persona.id {
            if let v = cv.voice(for: c) { users[v.identifier, default: []].append(c.name) }
        }
        let wanted: AVSpeechSynthesisVoiceGender = persona.female ? .female : .male
        let rows = voices.map { v in
            VoiceRow(id: v.identifier, label: CoachVoice.label(v), usedBy: (users[v.identifier] ?? []).joined(separator: ", "), voice: v)
        }
        matching = rows.filter { $0.voice.gender == wanted }
        others = rows.filter { $0.voice.gender != wanted }
        autoLabel = CoachVoice.label(cv.automaticVoice(for: persona))
        if let saved = cv.savedIdentifier(for: persona.id), voices.contains(where: { $0.identifier == saved }) {
            selected = saved
        } else { selected = auto }
        loaded = true
    }

    private func row(_ r: VoiceRow) -> some View {
        HStack(spacing: 12) {
            Button { CoachVoice.shared.speak(persona.greeting, as: persona, using: r.voice) } label: {
                Image(systemName: "play.fill").font(.footnote)
                    .frame(width: 36, height: 36)
                    .background(Color.brand.opacity(0.15), in: Circle())
                    .foregroundStyle(Color.brand)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hear \(r.label)")
            Button { selected = r.id } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(r.label).foregroundStyle(.primary)
                        if !r.usedBy.isEmpty {
                            Text("In use by \(r.usedBy)").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if selected == r.id { Image(systemName: "checkmark").foregroundStyle(Color.brand).fontWeight(.semibold) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
