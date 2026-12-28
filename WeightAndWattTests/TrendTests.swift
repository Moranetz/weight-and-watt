import XCTest
@testable import WeightAndWatt

final class TrendTests: XCTestCase {
    /// One snapshot per day starting 2026-01-01. Index 0 is the oldest day, the last index is "today".
    private func days(weights: [Double?], kcal: [Int?]) -> [DailySnapshot] {
        precondition(weights.count == kcal.count)
        let cal = Calendar(identifier: .gregorian)
        let start = cal.date(from: DateComponents(year: 2026, month: 1, day: 1))!
        return weights.indices.map {
            DailySnapshot(date: cal.date(byAdding: .day, value: $0, to: start)!,
                          weightLb: weights[$0], caloriesEaten: kcal[$0])
        }
    }

    private func steady(_ n: Int, from start: Double = 180, perDay: Double = 0) -> [Double?] {
        (0..<n).map { start + perDay * Double($0) }
    }

    private func flat(_ n: Int, _ kcal: Int) -> [Int?] { Array(repeating: kcal, count: n) }

    // MARK: - The number itself

    func testStableWeightMaintenanceEqualsIntake() {
        let t = Trend.compute(days(weights: steady(14), kcal: flat(14, 2200)), window: 7)
        XCTAssertEqual(t.status, .ready)
        XCTAssertEqual(t.estimatedTDEE, 2200)
        XCTAssertEqual(t.weeklyTrendChangeLb, 0)
    }

    /// Losing 0.1 lb a day is 350 kcal a day out of body mass, so someone eating 2000
    /// is burning 2350. Sixty days in, the smoothing lag has decayed to nothing.
    func testSteadyLossAddsTheDeficitToIntake() {
        let t = Trend.compute(days(weights: steady(60, perDay: -0.1), kcal: flat(60, 2000)), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2350)
        XCTAssertEqual(t.weeklyTrendChangeLb!, -0.7, accuracy: 0.001)
        XCTAssertEqual(t.projected4WeekChangeLb!, -2.8, accuracy: 0.004)
        XCTAssertEqual(t.tdeeDeltaFromLastWeek, 0)
    }

    func testSteadyGainSubtractsTheSurplusFromIntake() {
        let t = Trend.compute(days(weights: steady(60, perDay: 0.1), kcal: flat(60, 2600)), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2250)
    }

    /// One pound a week is the textbook 500 kcal a day. This pins the 3500 kcal/lb constant
    /// and the division by seven.
    func testOnePoundPerWeekIsFiveHundredKcalPerDay() {
        let t = Trend.compute(days(weights: steady(90, perDay: -1.0 / 7.0), kcal: flat(90, 1800)), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2300)
    }

    /// The trend is seeded with the first weigh-in, so in the second week of data it has not
    /// caught up with a real slope. The estimate moves the right way and falls short.
    func testEarlyEstimateLagsTowardIntake() {
        let t = Trend.compute(days(weights: steady(14, perDay: -0.1), kcal: flat(14, 2000)), window: 7)
        XCTAssertEqual(t.status, .ready)
        XCTAssertGreaterThan(t.estimatedTDEE!, 2300)
        XCTAssertLessThan(t.estimatedTDEE!, 2350)
    }

    func testNoisyWeighInsStayNearTheTrueNumber() {
        // Steady 0.1 lb/day loss with up to a pound of day-to-day scale noise.
        let noise: [Double] = [0.6, -0.8, 0.3, 1.0, -0.5, -0.2, 0.7, -1.0, 0.4, 0.1, -0.6, 0.9, -0.3, 0.2]
        let weights: [Double?] = (0..<60).map { 180 - 0.1 * Double($0) + noise[$0 % noise.count] }
        let t = Trend.compute(days(weights: weights, kcal: flat(60, 2000)), window: 7)
        XCTAssertEqual(Double(t.estimatedTDEE!), 2350, accuracy: 200)
    }

    func testIntakeIsAveragedOverTheSevenDaysBeforeTheLatestWeighIn() {
        var kcal = flat(30, 2000)
        for i in 22..<29 { kcal[i] = 2700 }
        let t = Trend.compute(days(weights: steady(30), kcal: kcal), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2700)
    }

    // MARK: - Today is still in progress

    /// At 9am today has 300 kcal logged. The day is not over, so it must not drag the
    /// average down. The old code averaged it in and reported 1757 here.
    func testPartiallyLoggedTodayDoesNotMoveTheEstimate() {
        var kcal = flat(30, 2000)
        kcal[29] = 300
        let t = Trend.compute(days(weights: steady(30), kcal: kcal), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2000)
    }

    func testNotHavingWeighedInYetTodayKeepsYesterdaysEstimate() {
        var weights = steady(30, perDay: -0.1)
        let full = Trend.compute(days(weights: Array(weights.dropLast()), kcal: flat(29, 2000)), window: 7)
        weights[29] = nil
        var kcal = flat(30, 2000)
        kcal[29] = nil
        let t = Trend.compute(days(weights: weights, kcal: kcal), window: 7)
        XCTAssertEqual(t.status, .ready)
        XCTAssertEqual(t.estimatedTDEE, full.estimatedTDEE)
    }

    // MARK: - Too little data

    func testNoDataAtAll() {
        let t = Trend.compute([], window: 7)
        XCTAssertEqual(t.status, .needsWeighIns(8))
        XCTAssertNil(t.estimatedTDEE)
        XCTAssertNil(t.weeklyTrendChangeLb)
        XCTAssertTrue(t.smoothedWeights.isEmpty)
    }

    func testFiveWeighInsIsCalibrating() {
        let t = Trend.compute(days(weights: steady(5), kcal: flat(5, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsWeighIns(3))
        XCTAssertEqual(t.calibrationDaysRemaining, 3)
        XCTAssertTrue(t.isCalibrating)
        XCTAssertNil(t.estimatedTDEE)
    }

    func testSevenWeighInsIsOneShort() {
        let t = Trend.compute(days(weights: steady(7), kcal: flat(7, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsWeighIns(1))
        XCTAssertNil(t.estimatedTDEE)
    }

    func testEightWeighInsIsTheFirstEstimate() {
        let t = Trend.compute(days(weights: steady(8), kcal: flat(8, 2100)), window: 7)
        XCTAssertEqual(t.status, .ready)
        XCTAssertEqual(t.estimatedTDEE, 2100)
        XCTAssertFalse(t.isCalibrating)
        XCTAssertNil(t.tdeeDeltaFromLastWeek, "there is no earlier week to compare against")
    }

    /// One weigh-in followed by nine days of food logging is not a weight trend. The old code
    /// counted the carried-forward average as eight weigh-ins and reported intake as maintenance.
    func testOneWeighInCarriedForwardIsNotATrend() {
        let weights: [Double?] = [180] + Array(repeating: nil, count: 9)
        let t = Trend.compute(days(weights: weights, kcal: flat(10, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsWeighIns(7))
        XCTAssertNil(t.estimatedTDEE)
    }

    func testDaysBeforeTheFirstWeighInDoNotCount() {
        let weights: [Double?] = Array(repeating: nil, count: 20) + steady(6).map { $0 }
        let t = Trend.compute(days(weights: weights, kcal: flat(26, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsWeighIns(2))
        XCTAssertEqual(t.smoothedWeights.prefix(20).compactMap { $0 }.count, 0)
    }

    // MARK: - Gaps

    func testEveryOtherDayWeighInsStillEstimate() {
        var weights = steady(30, perDay: -0.1)
        for i in stride(from: 1, to: 29, by: 2) { weights[i] = nil }
        let t = Trend.compute(days(weights: weights, kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(t.status, .ready)
        let every = Trend.compute(days(weights: steady(30, perDay: -0.1), kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(Double(t.estimatedTDEE!), Double(every.estimatedTDEE!), accuracy: 2)
    }

    func testInteriorGapIsFilledWithAStraightLine() {
        XCTAssertEqual(Trend.interpolated([nil, 180, nil, nil, 177, nil]), [nil, 180, 179, 178, 177, 177])
        XCTAssertEqual(Trend.interpolated([nil, nil]), [nil, nil])
        XCTAssertEqual(Trend.interpolated([]), [])
    }

    func testStaleWeighInsWithholdTheEstimate() {
        var weights = steady(30, perDay: -0.1)
        for i in 21..<30 { weights[i] = nil }   // last weigh-in nine days ago
        let t = Trend.compute(days(weights: weights, kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsRecentWeighIns)
        XCTAssertNil(t.estimatedTDEE)
        XCTAssertFalse(t.isCalibrating)
    }

    func testAWeekOldWeighInIsStillUsed() {
        var weights = steady(30)
        for i in 23..<30 { weights[i] = nil }   // last weigh-in seven days ago
        let t = Trend.compute(days(weights: weights, kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(t.status, .ready)
    }

    /// Ten early weigh-ins, nineteen days of nothing, then one today. A line drawn across
    /// the gap says little about this week, so the estimate waits for more weigh-ins.
    func testOneWeighInAfterALongGapIsNotEnough() {
        var weights = steady(30, perDay: -0.1)
        for i in 10..<29 { weights[i] = nil }
        let t = Trend.compute(days(weights: weights, kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(t.status, .needsRecentWeighIns)
        XCTAssertNil(t.estimatedTDEE)
    }

    // MARK: - Missing calories

    /// The old code averaged zero logged days as 0 kcal and reported a maintenance of 350.
    func testNoCaloriesThisWeekWithholdsTheEstimate() {
        var kcal = flat(30, 2000)
        for i in 22..<30 { kcal[i] = nil }
        let t = Trend.compute(days(weights: steady(30, perDay: -0.1), kcal: kcal), window: 7)
        XCTAssertEqual(t.status, .needsCalories(5))
        XCTAssertNil(t.estimatedTDEE)
        XCTAssertNotNil(t.weeklyTrendChangeLb, "the weight trend does not depend on food logging")
    }

    func testFiveLoggedDaysOfSevenIsEnough() {
        var kcal = flat(30, 2000)
        kcal[23] = nil
        kcal[26] = nil
        let t = Trend.compute(days(weights: steady(30), kcal: kcal), window: 7)
        XCTAssertEqual(t.status, .ready)
        XCTAssertEqual(t.estimatedTDEE, 2000)
    }

    func testFourLoggedDaysOfSevenIsNot() {
        var kcal = flat(30, 2000)
        for i in [23, 25, 27] { kcal[i] = nil }
        let t = Trend.compute(days(weights: steady(30), kcal: kcal), window: 7)
        XCTAssertEqual(t.status, .needsCalories(1))
    }

    /// Food logged every day since the last weigh-in and none before it. More food can't help.
    func testFoodLoggedAfterTheLastWeighInAsksForAWeighIn() {
        var weights = steady(30), kcal: [Int?] = Array(repeating: nil, count: 30)
        for i in 27..<30 { weights[i] = nil }          // last weigh-in three days ago
        for i in 24..<30 { kcal[i] = 2000 }
        XCTAssertEqual(Trend.compute(days(weights: weights, kcal: kcal), window: 7).status, .needsNewWeighIn)
        weights[29] = 180
        XCTAssertEqual(Trend.compute(days(weights: weights, kcal: kcal), window: 7).status, .ready, "the weigh-in it asked for must be enough")
    }

    /// The same, but one weigh-in wouldn't leave four in the window, so it mustn't promise that.
    func testOneWeighInIsNotPromisedWhenItWouldNotBeEnough() {
        var weights = steady(30), kcal: [Int?] = Array(repeating: nil, count: 30)
        for i in 24..<30 { weights[i] = nil }
        for i in 23..<30 { kcal[i] = 2000 }
        XCTAssertEqual(Trend.compute(days(weights: weights, kcal: kcal), window: 7).status, .needsRecentWeighIns)
    }

    func testNeverLoggingFood() {
        let t = Trend.compute(days(weights: steady(30), kcal: Array(repeating: nil, count: 30)), window: 7)
        XCTAssertEqual(t.status, .needsCalories(5))
    }

    // MARK: - Week over week

    func testWeekOverWeekReflectsAChangeInIntakeAtStableWeight() {
        var kcal = flat(30, 2000)
        for i in 22..<30 { kcal[i] = 2300 }
        let t = Trend.compute(days(weights: steady(30), kcal: kcal), window: 7)
        XCTAssertEqual(t.estimatedTDEE, 2300)
        XCTAssertEqual(t.tdeeDeltaFromLastWeek, 300)
    }

    // MARK: - Smoothing

    func testSmoothingWindowOfOneIsTheRawSeries() {
        let raw: [Double?] = [180, 181, 179]
        XCTAssertEqual(Trend.smoothedExponential(raw, alpha: 1), raw)
        XCTAssertEqual(Trend.compute(days(weights: raw, kcal: flat(3, 2000)), window: 1).smoothedWeights, raw)
    }

    func testExponentialSmoothingValues() {
        let out = Trend.smoothedExponential([nil, 100, 110, nil, 90], alpha: 0.5)
        XCTAssertEqual(out, [nil, 100, 105, 105, 97.5])
    }

    func testSmoothingDampsASingleSpike() {
        var weights = steady(30)
        weights[29] = 184   // a salty dinner
        let t = Trend.compute(days(weights: weights, kcal: flat(30, 2000)), window: 7)
        XCTAssertEqual(t.weeklyTrendChangeLb!, 1.0, accuracy: 0.001)
        // The raw jump would read as a 2000 kcal surplus. The trend takes a quarter of it.
        XCTAssertEqual(t.estimatedTDEE, 1500)
    }

    func testLongerSmoothingWindowReactsLess() {
        var weights = steady(30)
        weights[29] = 184
        let snaps = days(weights: weights, kcal: flat(30, 2000))
        let short = Trend.compute(snaps, window: 3).weeklyTrendChangeLb!
        let long = Trend.compute(snaps, window: 21).weeklyTrendChangeLb!
        XCTAssertGreaterThan(short, long)
    }

    // MARK: - The estimate does not depend on how much history is on screen

    /// The dashboard used to hand the chart's 7-day slice to the math, which can never hold
    /// eight weigh-ins, so the 7d view sat on "calibrating" forever. The math now takes the
    /// full history and the chart slices the result.
    func testSevenDaySliceAloneCannotEstimate() {
        let full = days(weights: steady(30, perDay: -0.1), kcal: flat(30, 2000))
        XCTAssertNil(Trend.compute(Array(full.suffix(7)), window: 7).estimatedTDEE)
        XCTAssertNotNil(Trend.compute(full, window: 7).estimatedTDEE)
    }

    // MARK: - Demo data

    func testDemoDataProducesAPlausibleEstimate() {
        for snaps in [MockData.ninetyDays(), MockData.thirtyDays()] {
            let t = Trend.compute(snaps, window: 7)
            XCTAssertEqual(t.status, .ready)
            XCTAssertTrue((1200...3500).contains(t.estimatedTDEE!), "got \(t.estimatedTDEE!)")
        }
    }
}
