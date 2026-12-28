import Foundation

/// Display units. Storage and math stay in pounds and kcal; these convert at the edge.
enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case lb, kg
    static let kgPerLb = 0.45359237

    var id: String { rawValue }
    var label: String { rawValue }

    func fromPounds(_ lb: Double) -> Double {
        self == .kg ? lb * Self.kgPerLb : lb
    }

    func toPounds(_ value: Double) -> Double {
        self == .kg ? value / Self.kgPerLb : value
    }
}

enum EnergyUnit: String, CaseIterable, Identifiable, Codable {
    case kcal, kJ
    static let kJPerKcal = 4.184

    var id: String { rawValue }
    var label: String { rawValue }

    func fromKcal(_ kcal: Int) -> Int {
        self == .kJ ? Int((Double(kcal) * Self.kJPerKcal).rounded()) : kcal
    }

    func toKcal(_ value: Int) -> Int {
        self == .kJ ? Int((Double(value) / Self.kJPerKcal).rounded()) : value
    }
}

enum NumberEntry {
    /// Parses what a decimal pad produces. Locales that use a decimal comma type "80,5",
    /// which `Double("80,5")` rejects.
    static func decimal(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }
}

/// Catches a slipped digit before it is saved. One weigh-in typed 30 lb low can add thousands of
/// calories to the day's target, because the trend reads it as weight already lost.
enum WeighInCheck {
    /// The nearest weigh-in on any other day. A day's own reading is left out, so correcting a
    /// typo isn't measured against the typo.
    static func nearest(to day: Date, in snapshots: [DailySnapshot]) -> (lb: Double, days: Int)? {
        let calendar = Calendar.current
        return snapshots.compactMap { s -> (lb: Double, days: Int)? in
            guard let lb = s.weightLb, !calendar.isDate(s.date, inSameDayAs: day) else { return nil }
            return (lb, abs(calendar.dateComponents([.day], from: s.date, to: day).day ?? 0))
        }.min { $0.days < $1.days }
    }

    /// What to ask when a weight is further from the nearest one than a body is likely to go:
    /// 4%, plus 0.3% for each day between them. Nil when it looks ordinary, or is the first.
    static func question(_ lb: Double, on day: Date, in snapshots: [DailySnapshot], unit: WeightUnit) -> String? {
        guard let last = nearest(to: day, in: snapshots), last.lb > 0 else { return nil }
        let allowed = last.lb * (0.04 + 0.003 * Double(last.days))
        guard abs(lb - last.lb) > allowed else { return nil }
        let gap = String(format: "%.1f", unit.fromPounds(abs(lb - last.lb)))
        let when = last.days == 1 ? "1 day away" : "\(last.days) days away"
        return "That's \(gap) \(unit.label) \(lb < last.lb ? "less" : "more") than your nearest weigh-in, \(when)."
    }
}
