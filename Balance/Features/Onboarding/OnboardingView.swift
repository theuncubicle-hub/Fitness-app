import SwiftData
import SwiftUI

/// First-run setup: a few questions, then her daily plan.
struct OnboardingView: View {
    var existing: UserProfile?
    @Environment(\.modelContext) private var context
    @State private var profile = UserProfile()
    @State private var step = 0
    @State private var currentKg: Double = 0
    @State private var connecting = false
    private let lastStep = 4

    var body: some View {
        VStack(spacing: 0) {
            if step > 0 {
                HStack {
                    Button { withAnimation(.snappy) { step -= 1 } } label: {
                        Image(systemName: "chevron.left").font(.headline).frame(width: 44, height: 44)
                    }
                    ProgressView(value: Double(step), total: Double(lastStep))
                        .tint(Color.brand)
                    Color.clear.frame(width: 44, height: 44)
                }
                .padding(.horizontal, 8)
            }

            Group {
                switch step {
                case 0: welcome
                case 1: aboutYou
                case 2: goal
                case 3: activity
                default: plan
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                    removal: .move(edge: .leading).combined(with: .opacity)))
            .id(step)

            Button(step == lastStep ? "Start using Balance" : step == 0 ? "Get started" : "Continue") { next() }
                .buttonStyle(.primary)
                .disabled(!canContinue)
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
        }
        .screenBackground()
        .onAppear {
            if let existing { profile = existing } else { profile.usesMetric = Locale.current.measurementSystem == .metric }
            if currentKg == 0 { currentKg = profile.startWeightKg }
        }
    }

    private var canContinue: Bool {
        switch step {
        case 1: return currentKg > 25 && profile.heightCm > 90
        case 2: return profile.goalWeightKg > 25
        default: return true
        }
    }

    private func next() {
        Haptics.tap()
        if step == 1 { profile.startWeightKg = currentKg }
        if step == 1 && profile.goalWeightKg == 65 { profile.goalWeightKg = currentKg }
        if step < lastStep {
            withAnimation(.snappy) { step += 1 }
        } else {
            finish()
        }
    }

    private func finish() {
        if existing == nil { context.insert(profile) }
        if currentKg > 0 { context.insert(WeightEntry(date: Date(), kg: currentKg)) }
        profile.onboarded = true
        try? context.save()
        Haptics.success()
    }

    // MARK: Steps

    private var welcome: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                ProgressRing(progress: 0.82, lineWidth: 18)
                Image(systemName: "fork.knife").font(.system(size: 30, weight: .semibold)).foregroundStyle(Color.brand)
                    .offset(x: -16, y: -6)
                Image(systemName: "dumbbell.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(Color.brand)
                    .offset(x: 18, y: 16)
            }
            .frame(width: 140, height: 140)
            Text("Balance").font(.system(size: 40, weight: .bold, design: .rounded))
            Text("Track what you eat and how you train,\nall in one place.")
                .font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Label("Everything stays on your iPhone", systemImage: "lock.fill")
                .font(.footnote.weight(.medium)).foregroundStyle(.secondary)
                .padding(.bottom, 12)
        }
        .padding(24)
    }

    private func header(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.largeTitle.weight(.bold))
            Text(subtitle).font(.body).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    private var aboutYou: some View {
        VStack(spacing: 8) {
            header("About you", "This sets your daily calorie budget.")
            Form {
                Section {
                    TextField("Your name or nickname", text: $profile.name)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                } header: {
                    Text("What should your coach call you?")
                } footer: {
                    Text("Your coach will call you this. You can change it anytime in Coach style.")
                }
                Picker("Sex", selection: Binding(get: { profile.sex }, set: { profile.sex = $0 })) {
                    ForEach(Sex.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    Picker("Birth year", selection: $profile.birthYear) {
                        ForEach((1930...2012).reversed(), id: \.self) { Text(String($0)).tag($0) }
                    }
                    HeightPicker(cm: $profile.heightCm, metric: profile.usesMetric)
                    WeightInput(label: "Current weight", kg: $currentKg, metric: profile.usesMetric)
                    Picker("Units", selection: $profile.usesMetric) {
                        Text("lb / ft").tag(false)
                        Text("kg / cm").tag(true)
                    }
                }
            }
            .scrollContentBackground(.hidden)
        }
    }

    private var goal: some View {
        let dir = GoalDirection.of(profile)
        return VStack(spacing: 8) {
            header("Your goal", "You can change this any time.")
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(GoalDirection.allCases) { option in
                        Button {
                            Haptics.tap()
                            profile.weeklyChangeKg = option.defaultChange
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: option.symbol)
                                    .font(.headline)
                                    .foregroundStyle(dir == option ? Color.white : Color.brand)
                                    .frame(width: 40, height: 40)
                                    .background(dir == option ? Color.brand : Color.brand.opacity(0.12), in: Circle())
                                Text(option.label).font(.headline).foregroundStyle(.primary)
                                Spacer()
                                if dir == option { Image(systemName: "checkmark").foregroundStyle(Color.brand).fontWeight(.bold) }
                            }
                            .card(padding: 14)
                            .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
                                .strokeBorder(dir == option ? Color.brand : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }

                    if dir != .maintain {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Pace").font(.headline)
                            Picker("Pace", selection: $profile.weeklyChangeKg) {
                                ForEach(dir.paces, id: \.self) { pace in
                                    Text(Units.weight(pace, metric: profile.usesMetric, decimals: 2)).tag(dir == .lose ? -pace : pace)
                                }
                            }
                            .pickerStyle(.segmented)
                            Text("per week. Slower is easier to stick with.").font(.caption).foregroundStyle(.secondary)
                            Divider()
                            WeightInput(label: "Goal weight", kg: $profile.goalWeightKg, metric: profile.usesMetric)
                        }
                        .card()
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var activity: some View {
        VStack(spacing: 8) {
            header("How active are you?", "Outside of workouts. Logged workouts add to your budget.")
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(ActivityLevel.allCases) { level in
                        Button {
                            Haptics.tap()
                            profile.activity = level
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(level.label).font(.headline).foregroundStyle(.primary)
                                    Text(level.detail).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if profile.activity == level {
                                    Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(Color.brand)
                                }
                            }
                            .card(padding: 14)
                            .overlay(RoundedRectangle(cornerRadius: Metrics.corner, style: .continuous)
                                .strokeBorder(profile.activity == level ? Color.brand : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    private var plan: some View {
        let t = DailyTargets.make(profile: profile, currentWeightKg: currentKg)
        return VStack(spacing: 16) {
            header("Your plan", "Here's your daily budget to start with.")
            VStack(spacing: 18) {
                VStack(spacing: 2) {
                    Text("\(t.calories)").font(.number(56, weight: .bold))
                    Text("calories a day").foregroundStyle(.secondary)
                }
                HStack(spacing: 12) {
                    macroTile("Protein", t.proteinG, .protein)
                    macroTile("Carbs", t.carbsG, .carbs)
                    macroTile("Fat", t.fatG, .fat)
                }
            }
            .card(padding: 20)
            .padding(.horizontal, 20)

            if HealthManager.shared.isAvailable {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        Image(systemName: "heart.fill").foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Color.pink, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Health & Watch").font(.headline)
                            Text("Sync food, weight and workouts. Track heart rate and calories from your watch.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Button {
                        connecting = true
                        Task {
                            let ok = await HealthManager.shared.requestAuthorization()
                            profile.healthEnabled = ok
                            HealthManager.shared.isEnabled = ok
                            connecting = false
                        }
                    } label: {
                        Label(profile.healthEnabled ? "Connected" : "Connect", systemImage: profile.healthEnabled ? "checkmark" : "link")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.soft)
                    .disabled(profile.healthEnabled || connecting)
                }
                .card()
                .padding(.horizontal, 20)
            }
            Spacer()
        }
    }

    private func macroTile(_ name: String, _ grams: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(grams)g").font(.number(20))
            Text(name).font(.caption).foregroundStyle(.secondary)
            Capsule().fill(color).frame(width: 28, height: 4)
        }
        .frame(maxWidth: .infinity)
    }
}
