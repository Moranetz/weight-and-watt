import XCTest
@testable import WeightAndWatt

final class TrendTests: XCTestCase {
    private func snap(_ daysAgo: Int, weight: Double?, kcal: Int?) -> DailySnapshot {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!
        return DailySnapshot(date: day, steps: nil, weightLb: weight, caloriesEaten: kcal, activeEnergyKcal: nil)
    }

    func testCalibratingWhenLessThanEightDays() {
        let snaps = (0..<5).reversed().map { snap($0, weight: 180, kcal: 2000) }
        let t = Trend.compute(snaps, window: 7)
        XCTAssertNil(t.estimatedTDEE)
        XCTAssertTrue(t.isCalibrating)
        XCTAssertGreaterThan(t.calibrationDaysRemaining, 0)
    }

    func testStableWeightTDEEEqualsEatenAverage() {
        let snaps = (0..<14).reversed().map { snap($0, weight: 180.0, kcal: 2200) }
        let t = Trend.compute(snaps, window: 7)
        XCTAssertNotNil(t.estimatedTDEE)
        XCTAssertEqual(t.estimatedTDEE!, 2200, accuracy: 5)
    }

    func testWeightLossInflatesTDEE() {
        var snaps: [DailySnapshot] = []
        for i in (0..<14).reversed() {
            snaps.append(snap(i, weight: 180.0 - Double(13 - i) * 0.1, kcal: 2000))
        }
        let t = Trend.compute(snaps, window: 7)
        XCTAssertNotNil(t.estimatedTDEE)
        XCTAssertGreaterThan(t.estimatedTDEE!, 2000)
    }

    func testWeightGainShrinksTDEE() {
        var snaps: [DailySnapshot] = []
        for i in (0..<14).reversed() {
            snaps.append(snap(i, weight: 180.0 + Double(13 - i) * 0.1, kcal: 2200))
        }
        let t = Trend.compute(snaps, window: 7)
        XCTAssertNotNil(t.estimatedTDEE)
        XCTAssertLessThan(t.estimatedTDEE!, 2200)
    }

    func testExponentialSmoothingRespondsToTrend() {
        let raw: [Double?] = [180, 181, 180, 179, 180, 181, 180, 179, 178, 177]
        let smoothed = Trend.smoothedExponential(raw, alpha: 0.3)
        let valid = smoothed.compactMap { $0 }
        XCTAssertEqual(valid.count, raw.count)
        XCTAssertLessThan(valid.last!, valid.first!)
    }

    func testDayBucketMidnightCutoffMatchesStartOfDay() {
        let cal = Calendar(identifier: .gregorian)
        let date = cal.date(from: DateComponents(year: 2026, month: 5, day: 14, hour: 2, minute: 30))!
        XCTAssertEqual(cal.dayBucket(for: date, cutoffHour: 0), cal.startOfDay(for: date))
    }

    func testDayBucket4amCutoffEarlyHoursBucketYesterday() {
        let cal = Calendar(identifier: .gregorian)
        let earlyMorning = cal.date(from: DateComponents(year: 2026, month: 5, day: 15, hour: 2, minute: 30))!
        let yesterday = cal.date(from: DateComponents(year: 2026, month: 5, day: 14))!
        XCTAssertEqual(cal.dayBucket(for: earlyMorning, cutoffHour: 4), yesterday)
    }

    func testDayBucket4amCutoffLateHoursStayCurrent() {
        let cal = Calendar(identifier: .gregorian)
        let evening = cal.date(from: DateComponents(year: 2026, month: 5, day: 14, hour: 23, minute: 0))!
        let today = cal.date(from: DateComponents(year: 2026, month: 5, day: 14))!
        XCTAssertEqual(cal.dayBucket(for: evening, cutoffHour: 4), today)
    }

    func testDayBucket4amCutoffOneAmTomorrowBucketsToday() {
        let cal = Calendar(identifier: .gregorian)
        let oneAmTomorrow = cal.date(from: DateComponents(year: 2026, month: 5, day: 15, hour: 1, minute: 0))!
        let today = cal.date(from: DateComponents(year: 2026, month: 5, day: 14))!
        XCTAssertEqual(cal.dayBucket(for: oneAmTomorrow, cutoffHour: 4), today)
    }
}
