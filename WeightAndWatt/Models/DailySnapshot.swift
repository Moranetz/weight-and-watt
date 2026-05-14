import Foundation

struct DailySnapshot: Identifiable, Hashable {
    let date: Date
    let steps: Int?
    let weightLb: Double?
    let caloriesEaten: Int?
    let activeEnergyKcal: Int?
    let proteinG: Double?
    let fatG: Double?
    let carbG: Double?

    init(date: Date,
         steps: Int? = nil,
         weightLb: Double? = nil,
         caloriesEaten: Int? = nil,
         activeEnergyKcal: Int? = nil,
         proteinG: Double? = nil,
         fatG: Double? = nil,
         carbG: Double? = nil) {
        self.date = date
        self.steps = steps
        self.weightLb = weightLb
        self.caloriesEaten = caloriesEaten
        self.activeEnergyKcal = activeEnergyKcal
        self.proteinG = proteinG
        self.fatG = fatG
        self.carbG = carbG
    }

    var id: Date { date }
}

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

enum MockData {
    static func ninetyDays() -> [DailySnapshot] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var snapshots: [DailySnapshot] = []
        var weight = 184.0
        let drift = -0.04
        for i in 0..<90 {
            let day = cal.date(byAdding: .day, value: -(89 - i), to: today)!
            let noise = (Double((i * 1109) % 13) - 6) * 0.08
            weight += drift + noise
            let calsBase = 2_050 - i * 4
            let calsVar = ((i * 7) % 11 - 5) * 60
            let activeBase = 320 + ((i * 13) % 9) * 30
            let stepsBase = 7_500 + ((i * 31) % 17) * 350
            let kcal = max(1_400, calsBase + calsVar)
            let proteinG = 110 + Double((i * 17) % 19) * 2.5
            let fatRatio = 0.30
            let fatG = (Double(kcal) * fatRatio) / 9.0
            let carbG = (Double(kcal) - (proteinG * 4 + fatG * 9)) / 4.0
            snapshots.append(DailySnapshot(
                date: day,
                steps: stepsBase,
                weightLb: weight,
                caloriesEaten: kcal,
                activeEnergyKcal: activeBase,
                proteinG: proteinG,
                fatG: max(0, fatG),
                carbG: max(0, carbG)
            ))
        }
        return snapshots
    }

    static func thirtyDays() -> [DailySnapshot] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var snapshots: [DailySnapshot] = []
        var weight = 181.2
        let drift = -0.05
        let noise: [Double] = [0.0, 0.4, -0.3, 0.2, -0.1, 0.5, -0.4, 0.1, 0.3, -0.2,
                               0.0, 0.4, -0.3, 0.1, -0.2, 0.3, -0.1, 0.0, 0.2, -0.4,
                               0.1, 0.3, -0.2, 0.0, 0.4, -0.3, 0.1, -0.1, 0.2, -0.2]
        let stepsSeed:   [Int] = [9_120, 7_440, 11_206, 6_800, 8_900, 10_540, 5_200, 9_870, 8_120, 7_650,
                                  10_900, 12_300, 6_410, 8_750, 9_980, 7_220, 11_540, 8_980, 9_310, 7_770,
                                  10_010, 8_440, 12_670, 6_900, 9_550, 8_810, 11_120, 7_330, 10_240, 8_431]
        let calsSeed:    [Int] = [2_410, 1_640, 2_350, 1_580, 2_280, 1_690, 2_410, 1_540, 2_180, 1_750,
                                  2_240, 1_590, 2_310, 1_490, 2_180, 1_640, 2_080, 1_540, 2_240, 1_580,
                                  2_120, 1_490, 2_310, 1_390, 2_010, 1_540, 2_180, 1_440, 1_980, 1_510]
        let activeSeed:  [Int] = [410, 320, 540, 290, 380, 510, 220, 470, 360, 330,
                                  490, 580, 280, 380, 460, 310, 540, 410, 430, 340,
                                  480, 370, 600, 290, 440, 400, 520, 320, 470, 380]

        for i in 0..<30 {
            let day = cal.date(byAdding: .day, value: -(29 - i), to: today)!
            weight += drift + noise[i]
            snapshots.append(DailySnapshot(
                date: day,
                steps: stepsSeed[i],
                weightLb: weight,
                caloriesEaten: calsSeed[i],
                activeEnergyKcal: activeSeed[i]
            ))
        }
        return snapshots
    }
}
