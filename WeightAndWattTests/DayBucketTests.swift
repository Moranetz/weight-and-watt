import XCTest
@testable import WeightAndWatt

final class DayBucketTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        return c
    }()

    private func at(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    func testMidnightCutoffMatchesStartOfDay() {
        XCTAssertEqual(cal.dayBucket(for: at(5, 14, 2, 30), cutoffHour: 0), at(5, 14))
    }

    func testFourAmCutoffPutsEarlyHoursOnThePreviousDay() {
        XCTAssertEqual(cal.dayBucket(for: at(5, 15, 2, 30), cutoffHour: 4), at(5, 14))
        XCTAssertEqual(cal.dayBucket(for: at(5, 15, 1, 0), cutoffHour: 4), at(5, 14))
        XCTAssertEqual(cal.dayBucket(for: at(5, 15, 3, 59), cutoffHour: 4), at(5, 14))
    }

    func testFourAmCutoffKeepsTheRestOfTheDay() {
        XCTAssertEqual(cal.dayBucket(for: at(5, 15, 4, 0), cutoffHour: 4), at(5, 15))
        XCTAssertEqual(cal.dayBucket(for: at(5, 14, 23, 0), cutoffHour: 4), at(5, 14))
    }

    func testBucketIntervalRunsCutoffToCutoff() {
        let interval = cal.bucketInterval(for: at(5, 14), cutoffHour: 4)
        XCTAssertEqual(interval.start, at(5, 14, 4))
        XCTAssertEqual(interval.end, at(5, 15, 4))
        XCTAssertEqual(cal.bucketInterval(for: at(5, 14), cutoffHour: 0), DateInterval(start: at(5, 14), end: at(5, 15)))
    }

    /// Every instant of a bucket's interval must bucket back to it, at every cutoff the
    /// settings screen allows.
    func testIntervalAndBucketAgree() {
        for cutoff in 0...8 {
            let bucket = at(5, 14)
            let interval = cal.bucketInterval(for: bucket, cutoffHour: cutoff)
            XCTAssertEqual(cal.dayBucket(for: interval.start, cutoffHour: cutoff), bucket)
            XCTAssertEqual(cal.dayBucket(for: interval.end.addingTimeInterval(-1), cutoffHour: cutoff), bucket)
            XCTAssertNotEqual(cal.dayBucket(for: interval.end, cutoffHour: cutoff), bucket)
            XCTAssertNotEqual(cal.dayBucket(for: interval.start.addingTimeInterval(-1), cutoffHour: cutoff), bucket)
        }
    }

    /// The old code stamped entries at midnight of the bucket's date. With a 4am cutoff
    /// midnight belongs to the day before, so every entry was filed one day early.
    func testMidnightStampLandsOnThePreviousDayWithACutoff() {
        XCTAssertEqual(cal.dayBucket(for: at(5, 14), cutoffHour: 4), at(5, 13))
    }

    func testEntryForTheCurrentBucketIsStampedNow() {
        let now = at(5, 15, 1, 30)   // 1:30am, still May 14 with a 4am cutoff
        let stamp = cal.entryDate(forBucket: at(5, 14), cutoffHour: 4, now: now)
        XCTAssertEqual(stamp, now)
    }

    func testEntryForAnotherDayReadsBackIntoThatDay() {
        let now = at(5, 20, 9)
        for cutoff in 0...8 {
            let stamp = cal.entryDate(forBucket: at(5, 14), cutoffHour: cutoff, now: now)
            XCTAssertEqual(cal.dayBucket(for: stamp, cutoffHour: cutoff), at(5, 14), "cutoff \(cutoff)")
        }
    }

    func testDaylightSavingDaysStillRoundTrip() {
        // 2026-03-08 is 23 hours long in Los Angeles, 2026-11-01 is 25.
        for bucket in [at(3, 8), at(11, 1)] {
            for cutoff in [0, 4] {
                let stamp = cal.entryDate(forBucket: bucket, cutoffHour: cutoff, now: at(6, 1))
                XCTAssertEqual(cal.dayBucket(for: stamp, cutoffHour: cutoff), bucket)
            }
        }
    }
}
