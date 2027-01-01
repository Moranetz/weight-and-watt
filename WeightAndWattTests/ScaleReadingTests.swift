import XCTest
@testable import WeightAndWatt

final class ScaleReadingTests: XCTestCase {
    private func days(_ weights: [Double?], _ kcal: [Int?]) -> [DailySnapshot] {
        zip(weights, kcal).enumerated().map { i, d in
            DailySnapshot(date: Date(timeIntervalSince1970: Double(i) * 86_400), weightLb: d.0, caloriesEaten: d.1)
        }
    }

    func testFourPoundsOvernightAfterASaltyDinnerIsMostlyWater() {
        let r = ScaleReading.read(days([180, 184], [3000, nil]), maintenance: 2300)
        XCTAssertEqual(r.verdict, .mostlyWater)
        XCTAssertEqual(r.changeLb!, 4, accuracy: 0.001)
        XCTAssertEqual(r.foodLb!, 0.2, accuracy: 0.001)
    }

    func testAFallCanBeMostlyWaterToo() {
        XCTAssertEqual(ScaleReading.read(days([184, 181], [1800, nil]), maintenance: 2300).verdict, .mostlyWater)
    }

    func testWhenFoodExplainsHalfItSaysSo() {
        let r = ScaleReading.read(days([180, 181], [4050, nil]), maintenance: 2300)
        XCTAssertEqual(r.foodLb!, 0.5, accuracy: 0.001)
        XCTAssertEqual(r.verdict, .mostlyFood)
    }

    /// Eating a lot can't explain a loss.
    func testFoodPullingTheOtherWayExplainsNothing() {
        XCTAssertEqual(ScaleReading.read(days([184, 181], [5000, nil]), maintenance: 2300).verdict, .mostlyWater)
    }

    func testUnderAPoundIsNoRealChangeAndOnePointZeroIsNot() {
        XCTAssertEqual(ScaleReading.read(days([180, 180.9], [2300, nil]), maintenance: 2300).verdict, .steady)
        XCTAssertEqual(ScaleReading.read(days([180, 180.96], [2300, nil]), maintenance: 2300).verdict, .mostlyWater)
    }

    func testWithoutAFoodLogItOnlyCallsAFastChangeWater() {
        XCTAssertEqual(ScaleReading.read(days([180, 182], [nil, nil]), maintenance: 2300).verdict, .mostlyWater)
        XCTAssertEqual(ScaleReading.read(days([180, nil, nil, 181.5], [2300, nil, 2300, nil]), maintenance: 2300).verdict, .longGap)
        XCTAssertEqual(ScaleReading.read(days([180, 182], [2300, nil]), maintenance: nil).verdict, .mostlyWater)
    }

    func testFirstWeighInLongGapAndNone() {
        XCTAssertEqual(ScaleReading.read([], maintenance: nil).verdict, .noWeighIn)
        XCTAssertEqual(ScaleReading.read(days([nil, 180], [2000, 2000]), maintenance: nil).verdict, .first)
        XCTAssertEqual(ScaleReading.read(days([180, nil, nil, nil, 184], [2300, 2300, 2300, 2300, nil]), maintenance: 2300).verdict, .longGap)
    }

    func testDemoDayShowsAPretzel() {
        let demo = MockData.ninetyDays()
        let r = ScaleReading.read(demo, maintenance: Trend.compute(demo, window: 7).estimatedTDEE)
        XCTAssertEqual(r.verdict, .mostlyWater)
        XCTAssertGreaterThan(r.changeLb!, 1)
    }
}
