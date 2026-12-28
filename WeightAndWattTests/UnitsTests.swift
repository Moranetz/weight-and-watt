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

    func testASlippedDigitIsQuestionedAndAnOrdinaryDayIsNot() {
        let start = Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 1_780_000_000))
        func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: start)! }
        let days = [DailySnapshot(date: day(0), weightLb: 181), DailySnapshot(date: day(1), weightLb: 180.2), DailySnapshot(date: day(2), weightLb: 150)]
        let ask = { (lb: Double, n: Int, unit: WeightUnit) in WeighInCheck.question(lb, on: day(n), in: Array(days.prefix(2)), unit: unit) }
        XCTAssertEqual(ask(150, 2, .lb), "That's 30.2 lb less than your nearest weigh-in, 1 day away.")
        XCTAssertEqual(ask(WeightUnit.kg.toPounds(180.2), 2, .kg)?.contains("kg more"), true, "pounds typed into a kg field")
        for lb in [175.0, 178, 180.2, 184, 187] { XCTAssertNil(ask(lb, 2, .lb)) }
        XCTAssertNil(ask(158, 41, .lb), "after forty days away, 22 lb is possible")
        XCTAssertNil(WeighInCheck.question(180, on: day(2), in: days, unit: .lb), "correcting a typo isn't measured against it")
        XCTAssertNil(WeighInCheck.question(180, on: day(0), in: [], unit: .lb))
    }
}
