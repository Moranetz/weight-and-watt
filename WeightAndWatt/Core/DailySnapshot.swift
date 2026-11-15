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
