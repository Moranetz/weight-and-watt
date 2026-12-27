import XCTest
@testable import WeightAndWatt

final class CalorieTargetTests: XCTestCase {
    func testOrdinaryTargetIsMaintenanceLessTheDeficit() {
        XCTAssertEqual(CalorieTarget.daily(maintenance: 2100, deficit: 240), 1860)
        XCTAssertFalse(CalorieTarget.isHeld(maintenance: 2100, deficit: 240))
    }

    func testNoSettingGoesUnderTheMinimum() {
        for maintenance in stride(from: 600, through: 4000, by: 50) {
            for deficit in stride(from: 0, through: 1000, by: 50) {
                let target = CalorieTarget.daily(maintenance: maintenance, deficit: deficit)
                XCTAssertGreaterThanOrEqual(target, CalorieTarget.minimum)
                XCTAssertEqual(CalorieTarget.isHeld(maintenance: maintenance, deficit: deficit),
                               target != maintenance - deficit)
            }
        }
    }
}
