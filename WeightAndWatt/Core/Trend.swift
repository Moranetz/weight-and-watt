import Foundation

/// Why there is, or is not, a maintenance number.
enum TrendStatus: Equatable {
    /// Fewer than `Trend.requiredWeighIns` days have a weigh-in. Carries how many are missing.
    case needsWeighIns(Int)
    /// Enough weigh-ins overall, but the latest one is too old or the last week is too sparse
    /// to say what the weight did over it.
    case needsRecentWeighIns
    /// The weight trend is known, but too few days in the window have calories logged.
    /// Carries how many more logged days are needed.
    case needsCalories(Int)
    /// Enough days are logged, but some of them come after the latest weigh-in, and the estimate
    /// can only use the days before one.
    case needsNewWeighIn
    case ready
}

struct TrendComputation {
    /// Trend weight in pounds, one entry per snapshot. Nil before the first weigh-in.
    let smoothedWeights: [Double?]
    let status: TrendStatus
    /// Maintenance estimate in kcal per day. Nil unless `status == .ready`.
    let estimatedTDEE: Int?
    /// Change in the estimate against the one from seven days earlier. Nil when the earlier
    /// week cannot be estimated.
    let tdeeDeltaFromLastWeek: Int?
    /// Change in trend weight, in pounds, over the seven days ending at the latest weigh-in.
    /// Nil when the first weigh-in is less than seven days before the latest.
    let weeklyTrendChangeLb: Double?
    let calibrationDaysRemaining: Int

    var isCalibrating: Bool { calibrationDaysRemaining > 0 }
    var projected4WeekChangeLb: Double? { weeklyTrendChangeLb.map { $0 * 4 } }
}

/// The maintenance estimate.
///
/// Energy balance over one week: what was eaten, minus the energy that went into or came out
/// of body mass, is what was burned.
///
///     maintenance = mean(kcal eaten per day) − (trend weight change in lb × 3500) / 7
///
/// The weight side uses a trend, because a single weigh-in moves a pound or two on water
/// alone. Missing days are filled by a straight line between the weigh-ins on either side,
/// then the series is exponentially smoothed.
///
/// The window is anchored on the latest weigh-in at index `b`. HealthKit weigh-ins are read as
/// the earliest of the day, so the weight at `b` reflects food through day `b − 1`. The weight
/// change from `b − 7` to `b` is therefore paired with the calories of days `b − 7 ..< b`. This
/// also keeps the current, half-logged day out of the average.
///
/// `snapshots` must hold one entry per calendar day, oldest first, with no days skipped.
/// Weights are pounds and calories are kcal, whatever unit the UI displays.
enum Trend {
    static let windowDays = 7
    /// Days with a weigh-in before any estimate is shown.
    static let requiredWeighIns = 8
    /// Weigh-ins needed inside the eight days the window spans.
    static let requiredWeighInsInWindow = 4
    /// Days in the window that must have calories logged.
    static let requiredLoggedDays = 5
    /// An estimate anchored on a weigh-in older than this many days is withheld.
    static let maxWeighInAgeDays = 7
    /// Energy stored in a pound of body mass change, the conventional 3500 kcal figure.
    static let kcalPerPound = 3500.0

    static func compute(_ snapshots: [DailySnapshot], window: Int) -> TrendComputation {
        let weights = snapshots.map { $0.weightLb }
        let alpha = 2.0 / Double(max(window, 1) + 1)
        let smoothed = smoothedExponential(interpolated(weights), alpha: alpha)

        let weighInIndices = weights.indices.filter { weights[$0] != nil }
        let remaining = max(0, requiredWeighIns - weighInIndices.count)

        func result(_ status: TrendStatus, tdee: Double? = nil, prior: Double? = nil, weekly: Double? = nil) -> TrendComputation {
            TrendComputation(
                smoothedWeights: smoothed,
                status: status,
                estimatedTDEE: tdee.map { Int($0.rounded()) },
                tdeeDeltaFromLastWeek: tdee.flatMap { now in prior.map { Int((now - $0).rounded()) } },
                weeklyTrendChangeLb: weekly,
                calibrationDaysRemaining: remaining
            )
        }

        guard let anchor = weighInIndices.last else { return result(.needsWeighIns(remaining)) }
        let weekly = trendChange(smoothed, endingAt: anchor)
        guard remaining == 0 else { return result(.needsWeighIns(remaining), weekly: weekly) }

        let age = snapshots.count - 1 - anchor
        let inWindow = weighInIndices.filter { $0 >= anchor - windowDays }.count
        guard age <= maxWeighInAgeDays, inWindow >= requiredWeighInsInWindow, weekly != nil else {
            return result(.needsRecentWeighIns, weekly: weekly)
        }

        guard let tdee = estimate(snapshots, smoothed, endingAt: anchor) else {
            // Logging more food can't help here: these days only count once there is a weigh-in after them.
            if age > 0, loggedCalories(snapshots, endingAt: snapshots.count - 1).count >= requiredLoggedDays {
                // One weigh-in today is only a fair ask if it would leave enough of them in the window.
                let today = snapshots.count - 1
                let after = weighInIndices.filter { $0 >= today - windowDays }.count + 1
                return result(after >= requiredWeighInsInWindow ? .needsNewWeighIn : .needsRecentWeighIns, weekly: weekly)
            }
            let logged = loggedCalories(snapshots, endingAt: anchor).count
            return result(.needsCalories(max(1, requiredLoggedDays - logged)), weekly: weekly)
        }
        let prior = estimate(snapshots, smoothed, endingAt: anchor - windowDays)
        return result(.ready, tdee: tdee, prior: prior, weekly: weekly)
    }

    /// Fills gaps between weigh-ins with a straight line. Days before the first weigh-in stay
    /// nil. Days after the last one hold its value, since there is nothing to draw a line to.
    static func interpolated(_ values: [Double?]) -> [Double?] {
        var out = values
        var lastKnown: Int? = nil
        for i in values.indices {
            guard let v = values[i] else { continue }
            if let l = lastKnown, i - l > 1, let start = values[l] {
                let step = (v - start) / Double(i - l)
                for j in (l + 1)..<i { out[j] = start + step * Double(j - l) }
            }
            lastKnown = i
        }
        if let l = lastKnown, let v = values[l], l + 1 < values.count {
            for j in (l + 1)..<values.count { out[j] = v }
        }
        return out
    }

    /// Exponential moving average. The first value seeds it, so the trend lags a real change
    /// for the first couple of weeks of data. A nil carries the previous average forward.
    static func smoothedExponential(_ values: [Double?], alpha: Double) -> [Double?] {
        var out: [Double?] = []
        out.reserveCapacity(values.count)
        var ema: Double? = nil
        for v in values {
            guard let v else { out.append(ema); continue }
            if let e = ema {
                ema = alpha * v + (1 - alpha) * e
            } else {
                ema = v
            }
            out.append(ema)
        }
        return out
    }

    private static func trendChange(_ smoothed: [Double?], endingAt b: Int) -> Double? {
        let a = b - windowDays
        guard a >= 0, b < smoothed.count, let start = smoothed[a], let end = smoothed[b] else { return nil }
        return end - start
    }

    private static func loggedCalories(_ snapshots: [DailySnapshot], endingAt b: Int) -> [Double] {
        let a = b - windowDays
        guard a >= 0, b <= snapshots.count else { return [] }
        return snapshots[a..<b].compactMap { $0.caloriesEaten.map(Double.init) }
    }

    private static func estimate(_ snapshots: [DailySnapshot], _ smoothed: [Double?], endingAt b: Int) -> Double? {
        guard let change = trendChange(smoothed, endingAt: b) else { return nil }
        let eaten = loggedCalories(snapshots, endingAt: b)
        guard eaten.count >= requiredLoggedDays else { return nil }
        let meanEaten = eaten.reduce(0, +) / Double(eaten.count)
        return meanEaten - change * kcalPerPound / Double(windowDays)
    }
}
