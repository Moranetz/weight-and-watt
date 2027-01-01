import Foundation
import WidgetKit

enum WidgetSync {
    private struct Payload: Codable {
        let date: Date
        let cutoffHour: Int
        /// Missing until the app has a maintenance estimate, as on the dashboard.
        let calGap: Int?
        let target: Int?
        let inDeficit: Bool
        let stepsMet: Bool
        let tdee: Int?
        let weightDelta: Double
        let weightSeries: [Double]
        let weightUnit: String
        let energyUnit: String
        /// Today's weigh-in as the dial says it. Missing until there is one.
        let onTheScale: String?
        let pretzel: Bool
    }

    static func push(snapshots: [DailySnapshot], stepGoal: Int, deficitTarget: Int, smoothing: Int, cutoffHour: Int,
                     weightUnit: WeightUnit, energyUnit: EnergyUnit, onTheScale: String?, pretzel: Bool) {
        let trend = Trend.compute(snapshots, window: smoothing)
        let today = snapshots.last
        let tdee = trend.estimatedTDEE
        let target = tdee.map { CalorieTarget.daily(maintenance: $0, deficit: deficitTarget) }
        let eaten = today?.caloriesEaten ?? 0
        let calGap = target.map { eaten - $0 }
        let stepsMet = (today?.steps ?? 0) >= stepGoal
        let smoothed = trend.smoothedWeights.compactMap { $0 }
        let weightDelta = trend.weeklyTrendChangeLb ?? 0
        let series = Array(smoothed.suffix(14))

        let payload = Payload(date: Date(), cutoffHour: cutoffHour, calGap: calGap, target: target,
                              inDeficit: (calGap ?? 1) <= 0, stepsMet: stepsMet, tdee: tdee,
                              weightDelta: weightDelta, weightSeries: series,
                              weightUnit: weightUnit.rawValue, energyUnit: energyUnit.rawValue, onTheScale: onTheScale, pretzel: pretzel)
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.melmarion.weightandwatt")?
            .appendingPathComponent("widget.json") else { return }
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
