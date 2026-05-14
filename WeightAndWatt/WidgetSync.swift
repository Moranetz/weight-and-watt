import Foundation
import WidgetKit

enum WidgetSync {
    private struct Payload: Codable {
        let date: Date
        let calGap: Int
        let target: Int
        let inDeficit: Bool
        let stepsMet: Bool
        let tdee: Int
        let weightDelta: Double
        let weightSeries: [Double]
    }

    static func push(snapshots: [DailySnapshot], stepGoal: Int, deficitTarget: Int, smoothing: Int, cutoffHour: Int = 0) {
        _ = cutoffHour // bucketed already by HealthStore; kept for future widget date label
        let trend = Trend.compute(snapshots, window: smoothing)
        let today = snapshots.last
        let tdee = trend.estimatedTDEE ?? 0
        let target = max(tdee - deficitTarget, 0)
        let eaten = today?.caloriesEaten ?? 0
        let calGap = eaten - target
        let stepsMet = (today?.steps ?? 0) >= stepGoal
        let smoothed = trend.smoothedWeights.compactMap { $0 }
        let weightDelta = smoothed.count >= 8 ? (smoothed.last! - smoothed[smoothed.count - 8]) : 0
        let series = Array(smoothed.suffix(14))

        let payload = Payload(date: Date(), calGap: calGap, target: target,
                              inDeficit: calGap <= 0, stepsMet: stepsMet, tdee: tdee,
                              weightDelta: weightDelta, weightSeries: series)
        guard let url = FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "group.com.melmarion.weightandwatt")?
            .appendingPathComponent("widget.json") else { return }
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: url, options: .atomic)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
