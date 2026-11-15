import XCTest
@testable import WeightAndWatt

final class UnitsTests: XCTestCase {
    func testPoundsPassThrough() {
        XCTAssertEqual(WeightUnit.lb.fromPounds(180), 180)
        XCTAssertEqual(WeightUnit.lb.toPounds(180), 180)
    }

    func testKilograms() {
        XCTAssertEqual(WeightUnit.kg.fromPounds(220.462), 100, accuracy: 0.001)
        XCTAssertEqual(WeightUnit.kg.toPounds(80), 176.37, accuracy: 0.01)
    }

    func testWeightRoundTrip() {
        for kg in [48.2, 80.0, 133.7] {
            XCTAssertEqual(WeightUnit.kg.fromPounds(WeightUnit.kg.toPounds(kg)), kg, accuracy: 1e-9)
        }
    }

    func testKilojoules() {
        XCTAssertEqual(EnergyUnit.kcal.fromKcal(2000), 2000)
        XCTAssertEqual(EnergyUnit.kJ.fromKcal(2000), 8368)
        XCTAssertEqual(EnergyUnit.kJ.toKcal(8368), 2000)
    }

    /// Showing a value in kJ and saving it back unchanged must not drift. Truncating instead
    /// of rounding loses a kcal on values like these.
    func testEnergyRoundTripDoesNotDrift() {
        for kcal in stride(from: 0, through: 5000, by: 7) {
            XCTAssertEqual(EnergyUnit.kJ.toKcal(EnergyUnit.kJ.fromKcal(kcal)), kcal)
        }
    }

    func testDecimalEntry() {
        XCTAssertEqual(NumberEntry.decimal("178.4"), 178.4)
        XCTAssertEqual(NumberEntry.decimal("80,5"), 80.5)
        XCTAssertEqual(NumberEntry.decimal(" 80 "), 80)
        XCTAssertNil(NumberEntry.decimal(""))
        XCTAssertNil(NumberEntry.decimal("abc"))
        XCTAssertNil(NumberEntry.decimal("1.2.3"))
        XCTAssertNil(NumberEntry.decimal("nan"))
    }

    func testSnapshotEditKeepsTheOtherFields() {
        var s = DailySnapshot(date: Date(timeIntervalSince1970: 0), steps: 9000, weightLb: 180,
                              caloriesEaten: 2000, activeEnergyKcal: 400, proteinG: 120, fatG: 60, carbG: 200)
        s.weightLb = 179.4
        XCTAssertEqual(s.proteinG, 120)
        XCTAssertEqual(s.fatG, 60)
        XCTAssertEqual(s.carbG, 200)
        XCTAssertEqual(s.steps, 9000)
    }
}
