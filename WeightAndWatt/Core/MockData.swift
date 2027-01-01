import Foundation

enum MockData {
    static func ninetyDays() -> [DailySnapshot] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var snapshots: [DailySnapshot] = []
        var weight = 198.0
        let drift = -0.20
        for i in 0..<90 {
            let day = cal.date(byAdding: .day, value: -(89 - i), to: today)!
            let noise = (Double((i * 1109) % 13) - 6) * 0.08
            weight += drift + noise
            let calsBase = 2_250 - i * 4
            let calsVar = ((i * 7) % 11 - 5) * 60
            let activeBase = 320 + ((i * 13) % 9) * 30
            let stepsBase = 7_500 + ((i * 31) % 17) * 350
            // Today is still being eaten.
            let kcal = i == 89 ? 1_240 : max(1_400, calsBase + calsVar)
            let proteinG = i == 89 ? 84 : 110 + Double((i * 17) % 19) * 2.5
            let fatRatio = 0.30
            let fatG = (Double(kcal) * fatRatio) / 9.0
            let carbG = (Double(kcal) - (proteinG * 4 + fatG * 9)) / 4.0
            snapshots.append(DailySnapshot(
                date: day,
                steps: stepsBase,
                // Yesterday ended with a salty dinner.
                weightLb: i == 89 ? weight + 2.6 : weight,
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
