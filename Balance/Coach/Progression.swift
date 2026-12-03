import Foundation
import SwiftData

/// Reads her plan, builds coach inputs, and learns from finished workouts.
enum Coach {
    static func input(profile: UserProfile, context: ModelContext, assessment: Assessment? = nil) -> CoachInput {
        let weights = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        let equipmentProfile = EquipmentProfile.active(in: context)
        return CoachInput(sex: profile.sex, age: profile.age, weightKg: weights.first?.kg ?? profile.startWeightKg,
                          metric: profile.usesMetric, assessment: assessment ?? profile.assessment ?? Assessment(),
                          equipment: equipmentProfile?.available ?? [],
                          equipmentName: equipmentProfile?.name ?? "home",
                          dumbbellMaxKg: equipmentProfile?.dumbbellMaxKg ?? 0,
                          owned: equipmentProfile?.ownedWeights ?? OwnedWeights())
    }

    static func plan(in context: ModelContext) -> TrainingPlan? {
        DocStore.load(TrainingPlan.self, key: TrainingPlan.storeKey, in: context)?.friendly()
    }

    static func save(_ plan: TrainingPlan, in context: ModelContext) {
        DocStore.save(plan, key: TrainingPlan.storeKey, in: context)
        try? context.save()
        Task { @MainActor in WatchPlanSync.publish() }
    }

    /// Builds a new plan, keeping working weights for exercises she was already doing.
    @discardableResult
    static func rebuildPlan(profile: UserProfile, context: ModelContext) -> TrainingPlan {
        var input = Coach.input(profile: profile, context: context)
        let program = ReadyProgram.current
        let templates = program.apply(to: &input)
        var plan = ProgramEngine.makePlan(input, profileID: EquipmentProfile.active(in: context)?.id, templates: templates)
        if program != .split { plan.name = program.title }
        if let old = self.plan(in: context) {
            var known: [String: PlanItem] = [:]
            for item in old.days.flatMap(\.items) { known[item.exerciseID] = item }
            for d in plan.days.indices {
                for i in plan.days[d].items.indices {
                    if let prior = known[plan.days[d].items[i].exerciseID], prior.weightKg > 0 {
                        plan.days[d].items[i].weightKg = prior.weightKg
                    }
                }
            }
            plan.completedWorkouts = old.completedWorkouts
            plan.notes = old.notes
        }
        plan.addNote("Your plan is ready", plan.summary, kind: "plan")
        save(plan, in: context)
        return plan
    }

    /// Keeps her plan doable: applies her requested split once, and swaps out any exercise
    /// that needs equipment she doesn't have (like chin-ups without a pull-up bar).
    static func repairPlan(profile: UserProfile, context: ModelContext) {
        guard let a = profile.assessment, var plan = plan(in: context) else { return }
        let key = "targetedSplitApplied"
        if a.usesTargetedSplit && a.targetDays == 3 && a.level != .advanced && !UserDefaults.standard.bool(forKey: key) {
            UserDefaults.standard.set(true, forKey: key)
            rebuildPlan(profile: profile, context: context)
            return
        }
        let input = Coach.input(profile: profile, context: context)
        // Home moves were added for movements that had no option without gym gear (back pulldowns,
        // hamstrings, triceps and more). Rebuild once for people whose plan was missing them.
        let homeKey = "homeMovesApplied"
        if !UserDefaults.standard.bool(forKey: homeKey) {
            UserDefaults.standard.set(true, forKey: homeKey)
            let gymPull: Set<String> = ["cableMachine", "latPulldown", "pullUpBar", "bands"]
            if input.equipment.isDisjoint(with: gymPull) {
                rebuildPlan(profile: profile, context: context)
                return
            }
        }
        let have = input.equipment.union([""])
        var changed = false
        for d in plan.days.indices {
            for i in plan.days[d].items.indices {
                let item = plan.days[d].items[i]
                guard let c = CoachLibrary.shared.exercise(item.exerciseID), !c.isAvailable(with: have) else { continue }
                let used = Set(plan.days[d].items.map(\.exerciseID))
                let pattern = c.pattern
                guard let alt = ProgramEngine.pick(pattern, input: input, excluding: used)
                        ?? ProgramEngine.pick(ProgramEngine.fallbackPattern[pattern] ?? pattern, input: input, excluding: used) else { continue }
                var swapped = ProgramEngine.makeItem(alt, input: input)
                swapped.id = item.id
                let oldName = ExerciseLibrary.shared.exercise(item.exerciseID)?.name ?? "that exercise"
                swapped.lastChange = "Swapped in for \(oldName), since you don't have the equipment for it."
                plan.days[d].items[i] = swapped
                changed = true
            }
        }
        if changed { save(plan, in: context) }
    }

    /// Swaps one exercise in her plan for another she picked.
    static func swap(dayID: String, itemID: String, to exerciseID: String, profile: UserProfile, context: ModelContext) {
        guard var plan = plan(in: context), let d = plan.days.firstIndex(where: { $0.id == dayID }),
              let i = plan.days[d].items.firstIndex(where: { $0.id == itemID }),
              let c = CoachLibrary.shared.exercise(exerciseID) else { return }
        var item = ProgramEngine.makeItem(c, input: Coach.input(profile: profile, context: context))
        item.id = itemID
        plan.days[d].items[i] = item
        save(plan, in: context)
    }

    // MARK: Starting a planned workout

    @discardableResult
    static func startWorkout(day: PlanDay, in context: ModelContext) -> Workout {
        let workout = Workout(name: day.name.contains(day.focus) ? day.name : "\(day.name) · \(day.focus)")
        workout.planDayID = day.id
        workout.clockStarted = false
        context.insert(workout)
        let plan = Coach.plan(in: context)
        let phase = ProgramPhase.position(plan: plan).phase
        var items = day.items
        if let plan, !day.isActive {
            let merged = MissedDay.takeMerged(plan: plan).filter { m in !items.contains { $0.exerciseID == m.exerciseID } }
            items.append(contentsOf: merged)
        }
        for (order, raw) in items.enumerated() {
            let item = phase.adjust(raw)
            let info = ExerciseLibrary.shared.exercise(item.exerciseID)
            let we = WorkoutExercise(exerciseID: item.exerciseID, name: info?.name ?? "Exercise", order: order, restSeconds: item.rest)
            we.planItemID = item.id
            we.repLow = item.repLow
            we.repHigh = item.repHigh
            context.insert(we)
            we.workout = workout
            for s in 0..<max(1, item.sets) {
                let set = WorkoutSet(order: s, weightKg: item.weightKg, reps: item.repLow)
                context.insert(set)
                set.exercise = we
            }
        }
        WatchLink.shared.send(title: workout.name)
        return workout
    }

    // MARK: Learning from a finished workout

    /// Updates weights and targets from what she actually did. Returns notes worth showing.
    @discardableResult
    static func learn(from workout: Workout, profile: UserProfile, context: ModelContext) -> [CoachNote] {
        guard !workout.planDayID.isEmpty, var plan = Coach.plan(in: context),
              let dayIndex = plan.days.firstIndex(where: { $0.id == workout.planDayID }) else { return [] }
        let metric = profile.usesMetric
        let owned = EquipmentProfile.active(in: context)?.ownedWeights ?? OwnedWeights()
        var notes: [CoachNote] = []
        for we in workout.exercises where !we.planItemID.isEmpty {
            guard let i = plan.days[dayIndex].items.firstIndex(where: { $0.id == we.planItemID }),
                  let coachEx = CoachLibrary.shared.exercise(plan.days[dayIndex].items[i].exerciseID) else { continue }
            var item = plan.days[dayIndex].items[i]
            let done = we.sets.filter { $0.isDone && $0.kind == .normal }
            guard !done.isEmpty else { continue }
            // Deload week is lighter on purpose: don't learn weights or reps from it.
            if ProgramPhase.position(plan: plan, at: workout.startedAt).phase == .deload { continue }
            // Targets for this phase (Build and Strength use fewer reps than the plan's base range).
            let repLow = we.repLow > 0 ? we.repLow : item.repLow
            let repHigh = we.repHigh > 0 ? we.repHigh : item.repHigh
            let name = we.name

            if coachEx.load.usesWeight {
                let used = done.map(\.weightKg).max() ?? item.weightKg
                if used > 0 && abs(used - item.weightKg) > 0.4 { item.weightKg = used }
            }
            // How hard it felt (RPE, if she rated sets): a max-effort day isn't the day to add weight.
            let rated = done.map(\.rpe).filter { $0 > 0 }
            let veryHard = !rated.isEmpty && Double(rated.reduce(0, +)) / Double(rated.count) >= 9.5
            let allTop = done.count >= item.sets && done.allSatisfy { $0.reps >= repHigh } && !veryHard
            let anyLow = done.contains { $0.reps < repLow }

            if allTop {
                item.strikes = 0
                if coachEx.load.usesWeight {
                    let old = item.weightKg
                    if let next = owned.nextUp(from: old, for: coachEx) {
                        item.weightKg = next
                    } else {
                        item.weightKg += ProgramEngine.increment(for: coachEx, metric: metric)
                    }
                    if item.weightKg <= old + 0.05 {
                        let msg = "You hit \(repHigh) reps on every set with your heaviest weight here. Keep it, slow each rep down to 3 seconds on the way down, and add a pause at the bottom. A heavier weight would be the next step up."
                        item.lastChange = msg
                        notes.append(CoachNote(title: "Outgrowing your weights: \(name)", body: msg, kind: "progress"))
                    } else {
                        let msg = "You hit \(repHigh) reps on every set at \(Units.weight(old, metric: metric, decimals: 0)). Next time try \(Units.weight(item.weightKg, metric: metric, decimals: 0)) and aim for \(repLow)–\(repHigh) reps again. That's progressive overload: small steps up, done automatically."
                        item.lastChange = msg
                        notes.append(CoachNote(title: "Add weight: \(name)", body: msg, kind: "progress"))
                    }
                } else if coachEx.isTimed {
                    item.repLow = min(90, item.repLow + 5)
                    item.repHigh = min(120, item.repHigh + 5)
                    let msg = "Solid holds. Your target is now \(item.repLow)–\(item.repHigh) seconds."
                    item.lastChange = msg
                    notes.append(CoachNote(title: "Longer holds: \(name)", body: msg, kind: "progress"))
                } else if let next = coachEx.next, let nextName = ExerciseLibrary.shared.exercise(next)?.name,
                          CoachLibrary.shared.exercise(next)?.isAvailable(with: Coach.input(profile: profile, context: context).equipment.union([""])) ?? false {
                    let msg = "\(item.repHigh) reps on every set means you're ready for a harder version: \(nextName). It's swapped in for next time."
                    let input = Coach.input(profile: profile, context: context)
                    if let nextEx = CoachLibrary.shared.exercise(next) {
                        var newItem = ProgramEngine.makeItem(nextEx, input: input)
                        newItem.id = item.id
                        newItem.lastChange = msg
                        item = newItem
                    }
                    notes.append(CoachNote(title: "Level up: \(name)", body: msg, kind: "progress"))
                } else if coachEx.load == .band {
                    let msg = "Every set hit \(item.repHigh) reps. Try the next heavier band."
                    item.lastChange = msg
                    notes.append(CoachNote(title: "Heavier band: \(name)", body: msg, kind: "progress"))
                }
            } else if anyLow {
                item.strikes += 1
                if item.strikes >= 2 && coachEx.load.usesWeight {
                    let step = ProgramEngine.step(for: coachEx, metric: metric)
                    item.weightKg = owned.options(for: coachEx) != nil
                        ? owned.snapDown(item.weightKg * 0.9, for: coachEx)
                        : ProgramEngine.roundDown(item.weightKg * 0.9, step: step)
                    item.strikes = 0
                    let msg = "This one has been tough two sessions in a row, so it's lighter next time: \(Units.weight(item.weightKg, metric: metric, decimals: 0)). Building back up with good form beats grinding through bad reps."
                    item.lastChange = msg
                    notes.append(CoachNote(title: "Ease off a little: \(name)", body: msg, kind: "deload"))
                }
            } else {
                item.strikes = 0
            }
            plan.days[dayIndex].items[i] = item
        }

        plan.completedWorkouts += 1
        // An extra (repeated) workout doesn't change what's next in the plan.
        if dayIndex == plan.nextDayIndex % max(1, plan.days.count) {
            plan.nextDayIndex = (dayIndex + 1) % max(1, plan.days.count)
        }
        if plan.level == .completeBeginner && plan.completedWorkouts == 12 {
            notes.append(CoachNote(title: "Ready for the next level?", body: "You've finished 12 planned workouts. You're probably ready to move up to the Novice plan, which adds a little more volume. Retake the assessment from the Me tab or ask the coach.", kind: "level"))
        } else if plan.level == .novice && plan.completedWorkouts == 36 {
            notes.append(CoachNote(title: "Ready for intermediate?", body: "36 workouts in with steady progress. An upper/lower split could suit you now. Retake the assessment when you're ready.", kind: "level"))
        }
        for n in notes.reversed() { plan.notes.insert(n, at: 0) }
        save(plan, in: context)
        Task { @MainActor in WidgetSync.update(context) }
        return notes
    }

    // MARK: Insights from her recent activity

    struct Insight: Identifiable, Hashable {
        var id: String { title }
        let title: String
        let body: String
        let symbol: String
    }

    static func insights(plan: TrainingPlan?, workouts: [Workout], todayProtein: Double, proteinTarget: Int) -> [Insight] {
        var out: [Insight] = []
        let cal = Calendar.current
        let finished = workouts.filter { $0.endedAt != nil }.sorted { $0.startedAt > $1.startedAt }
        if let plan {
            let weekStart = cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
            let thisWeek = finished.filter { $0.startedAt >= weekStart }.count
            let left = plan.daysPerWeek - thisWeek
            if left <= 0 {
                out.append(Insight(title: "Weekly goal done", body: "You've done \(thisWeek) workouts this week. Rest, walk or try a yoga session.", symbol: "checkmark.seal"))
            } else {
                out.append(Insight(title: "\(thisWeek) of \(plan.daysPerWeek) workouts this week", body: left == 1 ? "One more to hit your goal." : "\(left) to go. Up next: \(plan.nextDay?.name ?? "your next session").", symbol: "calendar"))
            }
        }
        if let last = finished.first {
            let days = cal.dateComponents([.day], from: last.startedAt.startOfDay, to: Date().startOfDay).day ?? 0
            if days >= 7 {
                out.append(Insight(title: "Welcome back", body: "It's been \(days) days. Start your next workout a little lighter than last time and build back up.", symbol: "hand.wave"))
            }
            let recentDays = Set(finished.prefix(4).map { $0.startedAt.startOfDay })
            let streak = (0..<4).filter { recentDays.contains(Date().startOfDay.adding(days: -$0)) }.count
            if streak >= 3 {
                out.append(Insight(title: "Time to recover", body: "You've trained \(streak) days in a row. Muscles grow while you rest, so consider a recovery yoga session or a walk today.", symbol: "bed.double"))
            }
        }
        let hour = cal.component(.hour, from: Date())
        if proteinTarget > 0 && hour >= 14 && todayProtein < Double(proteinTarget) * 0.5 {
            out.append(Insight(title: "Protein is running low", body: "You're at \(Int(todayProtein)) of \(proteinTarget) g. Check meal ideas on the Coach tab for high-protein options.", symbol: "fork.knife"))
        }
        return out
    }
}
