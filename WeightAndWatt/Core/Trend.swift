import Foundation

struct TrendComputation {
    let smoothedWeights: [Double?]
    let estimatedTDEE: Int?
    let tdeeDeltaFromLastWeek: Int
    let avgDailyDeficit: Int
    let projected4WeekChangeLb: Double
    let tdeeSeries: [Double?]
    let calibrationDaysRemaining: Int
    var isCalibrating: Bool { calibrationDaysRemaining > 0 }
}

enum Trend {
    static func smoothed(_ values: [Double?], window: Int) -> [Double?] {
        guard window > 1 else { return values }
        var out: [Double?] = []
        out.reserveCapacity(values.count)
        for i in values.indices {
            let lo = max(0, i - window + 1)
            let slice = values[lo...i].compactMap { $0 }
            out.append(slice.isEmpty ? nil : slice.reduce(0, +) / Double(slice.count))
        }
        return out
    }

    static func compute(_ snapshots: [DailySnapshot], window: Int) -> TrendComputation {
        let weights = snapshots.map { $0.weightLb }
        let smoothed = smoothedExponential(weights, alpha: 2.0 / Double(window + 1))

        let recent7 = snapshots.suffix(7)
        let prior7 = snapshots.dropLast(7).suffix(7)

        let avgEaten7 = mean(recent7.compactMap { $0.caloriesEaten.map(Double.init) })
        let avgEatenPrior7 = mean(prior7.compactMap { $0.caloriesEaten.map(Double.init) })

        let validWeights = smoothed.compactMap { $0 }
        let validEatenDays = snapshots.compactMap { $0.caloriesEaten }.count

        let canCompute = validWeights.count >= 8 && validEatenDays >= 7
        let calibrationDaysRemaining = max(0, 8 - validWeights.count)

        let weeklyDelta = weeklyWeightDelta(smoothed)
        let priorWeeklyDelta = weeklyWeightDelta(Array(smoothed.dropLast(7)))

        let dailyCaloricDelta = (weeklyDelta * 3500.0) / 7.0
        let tdeeRaw = avgEaten7 - dailyCaloricDelta
        let priorTDEE = avgEatenPrior7 - (priorWeeklyDelta * 3500.0 / 7.0)
        let projected4Wk = weeklyDelta * 4.0

        var tdeeSeries: [Double?] = []
        for i in snapshots.indices {
            guard i >= 7 else { tdeeSeries.append(nil); continue }
            let window7 = snapshots[(i - 6)...i]
            let eaten = mean(window7.compactMap { $0.caloriesEaten.map(Double.init) })
            let recentSmoothed = Array(smoothed.prefix(i + 1))
            let delta = weeklyWeightDelta(recentSmoothed)
            tdeeSeries.append(eaten - (delta * 3500.0 / 7.0))
        }

        return TrendComputation(
            smoothedWeights: smoothed,
            estimatedTDEE: canCompute ? Int(tdeeRaw.rounded()) : nil,
            tdeeDeltaFromLastWeek: canCompute ? Int((tdeeRaw - priorTDEE).rounded()) : 0,
            avgDailyDeficit: canCompute ? Int(dailyCaloricDelta.rounded()) : 0,
            projected4WeekChangeLb: canCompute ? projected4Wk : 0,
            tdeeSeries: tdeeSeries,
            calibrationDaysRemaining: calibrationDaysRemaining
        )
    }

    static func smoothedExponential(_ values: [Double?], alpha: Double) -> [Double?] {
        var out: [Double?] = []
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

    private static func mean(_ xs: [Double]) -> Double {
        xs.isEmpty ? 0 : xs.reduce(0, +) / Double(xs.count)
    }

    private static func weeklyWeightDelta(_ smoothed: [Double?]) -> Double {
        let nonNil = smoothed.compactMap { $0 }
        guard nonNil.count >= 8 else { return 0 }
        return nonNil.last! - nonNil[nonNil.count - 8]
    }
}
