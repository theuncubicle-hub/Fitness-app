import SwiftData
import SwiftUI

// MARK: - 13-week cycle: Foundation, Build, Strength, Deload

enum ProgramPhase: String, CaseIterable {
    case foundation, build, strength, deload

    var name: String {
        switch self {
        case .foundation: return "Foundation"
        case .build: return "Build"
        case .strength: return "Strength"
        case .deload: return "Deload"
        }
    }

    var weeksLabel: String {
        switch self {
        case .foundation: return "Weeks 1–4"
        case .build: return "Weeks 5–8"
        case .strength: return "Weeks 9–12"
        case .deload: return "Week 13"
        }
    }

    var detail: String {
        switch self {
        case .foundation: return "Learn the moves, moderate weights, 10–12 reps"
        case .build: return "A little heavier, 8–10 reps"
        case .strength: return "Heavier, 6–8 reps, longer rest"
        case .deload: return "Lighter week to recover"
        }
    }

    var length: Int { self == .deload ? 1 : 4 }

    struct Position {
        let phase: ProgramPhase
        /// 1-based week inside the phase.
        let week: Int
        var label: String { "\(phase.name) · week \(week) of \(phase.length)" }
    }

    static let startKey = "programStart"

    /// When the current cycle started. Defaults to the plan's creation date.
    static func start(plan: TrainingPlan?) -> Date {
        let saved = UserDefaults.standard.double(forKey: startKey)
        if saved > 0 { return Date(timeIntervalSince1970: saved) }
        let start = plan?.createdAt ?? Date()
        if plan != nil { UserDefaults.standard.set(start.timeIntervalSince1970, forKey: startKey) }
        return start
    }

    static func restart() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: startKey)
    }

    static func position(plan: TrainingPlan?, at date: Date = Date()) -> Position {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: start(plan: plan).startOfDay, to: date.startOfDay).day ?? 0
        let week = max(0, days / 7) % 13
        switch week {
        case 0..<4: return Position(phase: .foundation, week: week + 1)
        case 4..<8: return Position(phase: .build, week: week - 3)
        case 8..<12: return Position(phase: .strength, week: week - 7)
        default: return Position(phase: .deload, week: 1)
        }
    }

    /// The plan's targets for this phase. Only weighted moves change reps; deload trims sets and weight.
    func adjust(_ item: PlanItem) -> PlanItem {
        var out = item
        let weighted = item.weightKg > 0
        switch self {
        case .foundation:
            break
        case .build:
            if weighted {
                out.repLow = max(6, item.repLow - 2)
                out.repHigh = max(out.repLow + 2, item.repHigh - 2)
            }
        case .strength:
            if weighted {
                out.repLow = 6
                out.repHigh = 8
                out.rest = item.rest + 30
            }
        case .deload:
            out.sets = max(1, item.sets - 1)
            if weighted { out.weightKg = (item.weightKg * 0.7 * 2).rounded() / 2 }
        }
        return out
    }
}

// MARK: - Ready-made programs

enum ReadyProgram: String, CaseIterable, Identifiable {
    case split, homeBodyweight, dumbbellFullBody, gluteFocus, express, postpartum

    var id: String { rawValue }
    static let key = "readyProgram"

    static var current: ReadyProgram {
        ReadyProgram(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .split
    }

    var title: String {
        switch self {
        case .split: return "Your split"
        case .homeBodyweight: return "Home bodyweight"
        case .dumbbellFullBody: return "Dumbbell full body"
        case .gluteFocus: return "Glute focus"
        case .express: return "20-minute express"
        case .postpartum: return "Postpartum core-safe"
        }
    }

    var subtitle: String {
        switch self {
        case .split: return "Built from your answers"
        case .homeBodyweight: return "3 days · no equipment · 30 min"
        case .dumbbellFullBody: return "3 days · dumbbells only"
        case .gluteFocus: return "4 days · bands + dumbbells"
        case .express: return "3 days · short sessions"
        case .postpartum: return "3 days · gentle, no crunches or planks"
        }
    }

    /// Changes her answers and equipment to build this program. Nil templates means the usual ones.
    func apply(to input: inout CoachInput) -> [ProgramEngine.DayTemplate]? {
        switch self {
        case .split:
            return nil
        case .homeBodyweight:
            input.equipment = [EquipmentKind.mat.rawValue]
            input.equipmentName = "home"
            input.assessment.targetDays = 3
            input.assessment.sessionMinutes = 30
            input.assessment.splitStyle = "whole"
        case .dumbbellFullBody:
            let keep: Set<String> = [EquipmentKind.dumbbells.rawValue, EquipmentKind.adjustableDumbbells.rawValue,
                                     EquipmentKind.bench.rawValue, EquipmentKind.mat.rawValue]
            input.equipment = input.equipment.intersection(keep).union([EquipmentKind.dumbbells.rawValue])
            input.assessment.targetDays = 3
            input.assessment.splitStyle = "whole"
        case .gluteFocus:
            input.assessment.targetDays = 4
            input.equipment = input.equipment.union([EquipmentKind.bands.rawValue])
            return [
                .init(name: "Glutes A", focus: "Glutes & hamstrings", patterns: [.hinge, .glute, .lunge, .kneeCurl, .core]),
                .init(name: "Upper", focus: "Arms, chest & back", patterns: [.hPush, .hPull, .vPush, .vPull, .lateralDelt]),
                .init(name: "Glutes B", focus: "Glutes & quads", patterns: [.squat, .glute, .lunge, .hinge, .calves]),
                .init(name: "Whole body", focus: "Whole body", patterns: [.glute, .hPush, .hPull, .squat, .core]),
            ]
        case .express:
            input.assessment.targetDays = 3
            input.assessment.sessionMinutes = 20
            input.assessment.splitStyle = "whole"
        case .postpartum:
            input.assessment.pregnantOrPostpartum = true
            input.assessment.targetDays = 3
            input.assessment.splitStyle = "whole"
        }
        return nil
    }
}

// MARK: - Missed day

enum MissedDay {
    static let dismissedKey = "missedDayDismissed"
    static let mergeKey = "mergeItems"

    /// The planned workout she fell behind on, if any. Uses the gap her weekly goal allows.
    static func missed(plan: TrainingPlan, finished: [Workout], now: Date = Date()) -> PlanDay? {
        guard let next = plan.nextDay, !next.isActive else { return nil }
        let cal = Calendar.current
        guard let last = finished.first(where: { !$0.planDayID.isEmpty }) else { return nil }
        let gap = Int((7.0 / Double(max(1, plan.daysPerWeek))).rounded(.up))
        let since = cal.dateComponents([.day], from: last.startedAt.startOfDay, to: now.startOfDay).day ?? 0
        guard since > gap, since < 14 else { return nil }
        if cal.isDateInToday(finished.first?.startedAt ?? .distantPast) { return nil }
        let dismissed = UserDefaults.standard.double(forKey: dismissedKey)
        if dismissed > 0, cal.isDate(Date(timeIntervalSince1970: dismissed), inSameDayAs: now) { return nil }
        return next
    }

    /// The day it was due, for the headline.
    static func dueDate(plan: TrainingPlan, finished: [Workout]) -> Date? {
        guard let last = finished.first(where: { !$0.planDayID.isEmpty }) else { return nil }
        let gap = Int((7.0 / Double(max(1, plan.daysPerWeek))).rounded(.up))
        return last.startedAt.adding(days: gap)
    }

    static func dismissToday() {
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: dismissedKey)
    }

    /// Main moves only, two sets each, for the 20-minute version.
    static func shortened(_ day: PlanDay) -> PlanDay {
        var d = day
        d.name = "\(day.name) (20 min)"
        d.items = Array(day.items.filter { $0.pattern != .conditioning }.prefix(3)).map { var i = $0; i.sets = min(2, i.sets); return i }
        return d
    }

    /// Skips the missed day; optionally carries two key moves into the next workout.
    static func skip(_ day: PlanDay, merge: Bool, context: ModelContext) {
        guard var plan = Coach.plan(in: context) else { return }
        if let i = plan.days.firstIndex(where: { $0.id == day.id }) {
            plan.nextDayIndex = (i + 1) % max(1, plan.days.count)
        }
        if merge {
            let ids = day.items.filter { $0.pattern != .conditioning }.prefix(2).map(\.id)
            UserDefaults.standard.set(Array(ids), forKey: mergeKey)
        }
        Coach.save(plan, in: context)
        dismissToday()
    }

    /// Items carried over from a skipped day, used once.
    static func takeMerged(plan: TrainingPlan) -> [PlanItem] {
        let ids = UserDefaults.standard.stringArray(forKey: mergeKey) ?? []
        guard !ids.isEmpty else { return [] }
        UserDefaults.standard.removeObject(forKey: mergeKey)
        let all = plan.days.flatMap(\.items)
        return ids.compactMap { id in all.first { $0.id == id } }.map { var i = $0; i.sets = min(2, i.sets); return i }
    }
}

struct MissedDayCard: View {
    let day: PlanDay
    let due: Date?
    var doToday: () -> Void
    var doShort: () -> Void
    var skip: (_ merge: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(headline).font(.headline)
            Text("No big deal. How do you want to handle it?").font(.subheadline).foregroundStyle(.secondary)
            option("Do it today", "Picks up right where you left off", action: doToday)
            option("Do a 20-minute version", "Hits the main moves; skips accessories", action: doShort)
            option("Skip it", "Moves on to the next workout in your plan") { skip(false) }
            option("Merge into the next workout", "Adds 2 key moves from \(day.name) to your next one") { skip(true) }
        }
        .card()
    }

    private var headline: String {
        if let due { return "You missed \(day.name) on \(due.formatted(.dateTime.weekday(.wide)))" }
        return "You missed \(day.name)"
    }

    private func option(_ title: String, _ detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(12)
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.secondary.opacity(0.3)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Program screen

struct ProgramPhaseView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var confirming: ReadyProgram?
    @State private var current = ReadyProgram.current

    var body: some View {
        PlanReader { plan in
            let pos = ProgramPhase.position(plan: plan)
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Now").font(.caption).foregroundStyle(.secondary)
                        Text(pos.label).font(.title3.weight(.bold))
                        HStack(spacing: 4) {
                            ForEach(0..<pos.phase.length, id: \.self) { i in
                                Capsule().fill(i < pos.week ? Color.brand : Color.secondary.opacity(0.2)).frame(height: 8)
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section {
                    ForEach(ProgramPhase.allCases, id: \.self) { p in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(p.weeksLabel) · \(p.name)").font(.subheadline.weight(.semibold))
                                Text(p.detail).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if p == pos.phase { Image(systemName: "circle.fill").font(.caption2).foregroundStyle(Color.brand) }
                        }
                    }
                    Button("Start over at week 1") { ProgramPhase.restart() }
                } header: {
                    Text("13-week cycle")
                } footer: {
                    Text("Your coach changes reps and rest for each phase. Deload week uses about 70% of your weights and one less set, then the cycle repeats.")
                }
                Section("Programs") {
                    ForEach(ReadyProgram.allCases) { p in
                        Button { if p != current { confirming = p } } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(p.title + (p == current ? " (current)" : "")).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                    Text(p.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if p == current { Image(systemName: "checkmark").foregroundStyle(Color.brand) }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Your program")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(confirming.map { "Switch to \($0.title)?" } ?? "", isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }), titleVisibility: .visible) {
                if let p = confirming {
                    Button("Switch") {
                        UserDefaults.standard.set(p.rawValue, forKey: ReadyProgram.key)
                        ProgramPhase.restart()
                        Coach.rebuildPlan(profile: profile, context: context)
                        current = p
                        Haptics.success()
                    }
                }
            } message: {
                Text("Your coach builds a new plan and keeps the weights you've been using. Your workout history stays.")
            }
        }
    }
}
