import SwiftUI
import UserNotifications

/// When she likes to weigh in. She can always log a weight any time; this decides when Today reminds her.
struct WeighInSchedule: Codable, Equatable {
    enum Frequency: String, Codable, CaseIterable, Identifiable {
        case daily, fewTimesAWeek, weekly, everyTwoWeeks
        var id: String { rawValue }
        var label: String {
            switch self {
            case .daily: return "Every day"
            case .fewTimesAWeek: return "A few times a week"
            case .weekly: return "Once a week"
            case .everyTwoWeeks: return "Every two weeks"
            }
        }
    }

    var frequency: Frequency = .weekly
    /// Calendar weekdays (1 = Sunday … 7 = Saturday).
    var weekdays: Set<Int> = [2]
    var reminderOn = false
    var hour = 7
    var minute = 0

    private static let key = "weighInSchedule"

    static func load() -> WeighInSchedule {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(WeighInSchedule.self, from: data) else { return WeighInSchedule() }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
        scheduleReminders()
    }

    /// Is today a weigh-in day, and she hasn't weighed in yet today?
    func isDue(on date: Date = Date(), lastWeighIn: Date?) -> Bool {
        let cal = Calendar.current
        if let last = lastWeighIn, cal.isDate(last, inSameDayAs: date) { return false }
        guard let last = lastWeighIn else { return true }
        let weekday = cal.component(.weekday, from: date)
        switch frequency {
        case .daily: return true
        case .fewTimesAWeek, .weekly: return weekdays.contains(weekday)
        case .everyTwoWeeks:
            let days = cal.dateComponents([.day], from: last, to: date).day ?? 0
            return weekdays.contains(weekday) && days >= 10
        }
    }

    var summary: String {
        let names = Calendar.current.shortWeekdaySymbols
        let dayText = weekdays.sorted().map { names[$0 - 1] }.joined(separator: ", ")
        switch frequency {
        case .daily: return "Every day"
        case .fewTimesAWeek: return dayText.isEmpty ? "Pick days" : dayText
        case .weekly: return dayText.isEmpty ? "Weekly" : "\(dayText)s"
        case .everyTwoWeeks: return dayText.isEmpty ? "Every 2 weeks" : "Every other \(dayText)"
        }
    }

    // MARK: Reminders

    func scheduleReminders() {
        let center = UNUserNotificationCenter.current()
        let ids = (1...7).map { "weighin-\($0)" }
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard reminderOn else { return }
        let days: Set<Int> = frequency == .daily ? Set(1...7) : weekdays
        for d in days {
            let content = UNMutableNotificationContent()
            content.title = "Weigh-in day"
            content.body = "Step on the scale before breakfast, then log it in Balance."
            content.sound = .default
            var comps = DateComponents()
            comps.weekday = d
            comps.hour = hour
            comps.minute = minute
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: "weighin-\(d)", content: content, trigger: trigger))
        }
    }
}

/// More › Weigh-ins.
struct WeighInSettingsView: View {
    @State private var schedule = WeighInSchedule.load()
    @State private var time = Date()
    @State private var denied = false

    var body: some View {
        Form {
            Section {
                Picker("How often", selection: $schedule.frequency) {
                    ForEach(WeighInSchedule.Frequency.allCases) { Text($0.label).tag($0) }
                }
            } footer: {
                Text("You can log a weight any time from the + button on Today or from Progress. This only decides when Today reminds you.")
            }

            if schedule.frequency != .daily {
                Section(schedule.frequency == .fewTimesAWeek ? "Which days" : "Which day") {
                    let names = Calendar.current.weekdaySymbols
                    ForEach(1...7, id: \.self) { d in
                        Button {
                            if schedule.frequency == .fewTimesAWeek {
                                if schedule.weekdays.contains(d) { schedule.weekdays.remove(d) } else { schedule.weekdays.insert(d) }
                            } else {
                                schedule.weekdays = [d]
                            }
                        } label: {
                            HStack {
                                Text(names[d - 1]).foregroundStyle(.primary)
                                Spacer()
                                if schedule.weekdays.contains(d) {
                                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.brand)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                Toggle("Remind me", isOn: $schedule.reminderOn)
                if schedule.reminderOn {
                    DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                }
            } footer: {
                if denied {
                    Text("Notifications are off for Balance. Turn them on in the Settings app under Notifications › Balance.")
                } else {
                    Text("Weighing in at the same time, before breakfast, gives the clearest trend.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle("Weigh-ins")
        .onAppear {
            time = Calendar.current.date(from: DateComponents(hour: schedule.hour, minute: schedule.minute)) ?? Date()
        }
        .onChange(of: time) { _, t in
            let c = Calendar.current.dateComponents([.hour, .minute], from: t)
            schedule.hour = c.hour ?? 7
            schedule.minute = c.minute ?? 0
        }
        .onChange(of: schedule.frequency) { _, f in
            if f == .fewTimesAWeek && schedule.weekdays.count < 2 { schedule.weekdays = [2, 4, 6] }
            if (f == .weekly || f == .everyTwoWeeks) && schedule.weekdays.count != 1 { schedule.weekdays = [schedule.weekdays.min() ?? 2] }
        }
        .onChange(of: schedule.reminderOn) { _, on in
            guard on else { return }
            Task {
                let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
                denied = !ok
                if !ok { schedule.reminderOn = false }
            }
        }
        .onChange(of: schedule) { _, s in s.save() }
    }
}
