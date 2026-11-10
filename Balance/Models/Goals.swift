import Foundation

/// Daily targets worked out from her profile.
struct DailyTargets {
    var calories: Int
    var proteinG: Int
    var carbsG: Int
    var fatG: Int
    var maintenance: Int
    var fiberG: Int = 25

    static func make(profile: UserProfile, currentWeightKg: Double?) -> DailyTargets {
        let weight = currentWeightKg ?? profile.startWeightKg
        let age = Double(max(14, Calendar.current.component(.year, from: Date()) - profile.birthYear))
        // Mifflin–St Jeor
        var bmr = 10 * weight + 6.25 * profile.heightCm - 5 * age
        bmr += profile.sex == .male ? 5 : -161
        let maintenance = bmr * profile.activity.factor
        // 1 kg of body weight ≈ 7,700 kcal
        let daily = maintenance + profile.weeklyChangeKg * 7700 / 7
        let floor: Double = profile.sex == .male ? 1500 : 1200
        let calories = profile.calorieOverride.map(Double.init) ?? max(floor, daily)
        let rounded = Int((calories / 10).rounded() * 10)
        let fiber = max(21, Int((Double(rounded) / 1000 * 14).rounded()))
        if profile.useCoachMacros, let a = profile.assessment {
            // Protein by body weight; fat at 30%; the rest from carbs.
            let ref = NutritionCoach.referenceWeight(weightKg: weight, heightCm: profile.heightCm)
            var protein = ref * NutritionCoach.proteinPerKg(a, age: Int(age))
            protein = min(protein, Double(rounded) * 0.4 / 4)
            let fat = Double(rounded) * 0.30 / 9
            let carbs = max(0, (Double(rounded) - protein * 4 - fat * 9) / 4)
            return DailyTargets(calories: rounded, proteinG: Int(protein.rounded()), carbsG: Int(carbs.rounded()),
                                fatG: Int(fat.rounded()), maintenance: Int(maintenance.rounded()), fiberG: fiber)
        }
        return DailyTargets(
            calories: rounded,
            proteinG: Int((Double(rounded) * profile.proteinPct / 4).rounded()),
            carbsG: Int((Double(rounded) * profile.carbsPct / 4).rounded()),
            fatG: Int((Double(rounded) * profile.fatPct / 9).rounded()),
            maintenance: Int(maintenance.rounded()),
            fiberG: fiber
        )
    }
}

// MARK: - Units

enum Units {
    static let lbPerKg = 2.2046226218

    static func weight(_ kg: Double, metric: Bool, decimals: Int = 1) -> String {
        let value = metric ? kg : kg * lbPerKg
        return value.formatted(.number.precision(.fractionLength(0...decimals))) + (metric ? " kg" : " lb")
    }

    static func weightValue(_ kg: Double, metric: Bool) -> Double { metric ? kg : kg * lbPerKg }
    static func kg(from value: Double, metric: Bool) -> Double { metric ? value : value / lbPerKg }
    static func weightUnit(metric: Bool) -> String { metric ? "kg" : "lb" }

    /// Liftable weight shown in the set table (lb rounded to 0.5, kg to 0.25).
    static func liftValue(_ kg: Double, metric: Bool) -> Double {
        let raw = weightValue(kg, metric: metric)
        let step = metric ? 0.25 : 0.5
        return (raw / step).rounded() * step
    }

    static func height(_ cm: Double, metric: Bool) -> String {
        if metric { return "\(Int(cm.rounded())) cm" }
        let totalInches = Int((cm / 2.54).rounded())
        return "\(totalInches / 12)′ \(totalInches % 12)″"
    }
}

extension Double {
    var clean: String { formatted(.number.precision(.fractionLength(0...1))) }
    var whole: String { formatted(.number.precision(.fractionLength(0))) }
}

extension TimeInterval {
    var clock: String {
        let total = Int(self)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }
    var shortDuration: String {
        let minutes = Int(self) / 60
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self) ?? self }
    var isToday: Bool { Calendar.current.isDateInToday(self) }
}
