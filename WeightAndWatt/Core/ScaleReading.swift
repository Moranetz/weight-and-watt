import Foundation

/// What the latest weigh-in says next to the one before it, and how much of the change food can explain.
///
/// A pound of body mass is about 3,500 kcal. Two pounds overnight would need about 7,000 kcal eaten
/// beyond what was burned, so when the food log falls well short of that, most of the change is water
/// and whatever is still being digested.
struct ScaleReading: Equatable {
    enum Verdict: Equatable {
        case noWeighIn
        /// Nothing to compare with yet.
        case first
        /// The last weigh-in is too far back for a day-to-day reading.
        case longGap
        /// Under a pound either way.
        case steady
        case mostlyWater
        /// Food explains at least half of it.
        case mostlyFood
    }

    let verdict: Verdict
    let latestLb: Double?
    let latestDate: Date?
    let previousDate: Date?
    let changeLb: Double?
    /// The part of the change food accounts for. Nil without a maintenance number or a full food log.
    let foodLb: Double?

    static let smallestRealChangeLb = 1.0
    static let longestGapDays = 3

    /// `snapshots` holds one entry per day, oldest first, as for `Trend.compute`.
    static func read(_ snapshots: [DailySnapshot], maintenance: Int?) -> ScaleReading {
        let days = snapshots.indices.filter { snapshots[$0].weightLb != nil }
        guard let b = days.last, let now = snapshots[b].weightLb else {
            return ScaleReading(verdict: .noWeighIn, latestLb: nil, latestDate: nil, previousDate: nil, changeLb: nil, foodLb: nil)
        }
        guard let a = days.dropLast().last, let before = snapshots[a].weightLb else {
            return ScaleReading(verdict: .first, latestLb: now, latestDate: snapshots[b].date, previousDate: nil, changeLb: nil, foodLb: nil)
        }
        let change = now - before
        // A weigh-in is read as the first of its day, so it reflects food through the day before.
        let eaten = snapshots[a..<b].compactMap(\.caloriesEaten)
        let food: Double? = maintenance.flatMap { m in
            eaten.count == b - a ? Double(eaten.reduce(0, +) - m * (b - a)) / Trend.kcalPerPound : nil
        }
        func result(_ v: Verdict) -> ScaleReading {
            ScaleReading(verdict: v, latestLb: now, latestDate: snapshots[b].date, previousDate: snapshots[a].date, changeLb: change, foodLb: food)
        }
        if b - a > longestGapDays { return result(.longGap) }
        // Rounded as it's shown, so a reading of 1.0 never says nothing changed.
        if (abs(change) * 10).rounded() / 10 < smallestRealChangeLb { return result(.steady) }
        if let food {
            return result(food * (change < 0 ? -1 : 1) >= abs(change) / 2 ? .mostlyFood : .mostlyWater)
        }
        // Without a food log, only a pound a day or more is too fast to be anything else.
        return result(abs(change) / Double(b - a) >= smallestRealChangeLb ? .mostlyWater : .longGap)
    }
}
