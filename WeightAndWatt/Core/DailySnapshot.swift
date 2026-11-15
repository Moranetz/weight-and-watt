import Foundation

/// One calendar day. Weight is stored in pounds and energy in kcal, whatever the UI displays.
struct DailySnapshot: Identifiable, Hashable {
    let date: Date
    var steps: Int?
    var weightLb: Double?
    var caloriesEaten: Int?
    var activeEnergyKcal: Int?
    var proteinG: Double?
    var fatG: Double?
    var carbG: Double?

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
