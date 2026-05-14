import Foundation

final class DemoStore {
    static let shared = DemoStore()

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("demo_snapshots.json")
    }()

    func load() -> [DailySnapshot]? {
        guard let data = try? Data(contentsOf: url),
              let codables = try? JSONDecoder().decode([CodableSnapshot].self, from: data)
        else { return nil }
        return codables.map { $0.toSnapshot() }
    }

    func save(_ snapshots: [DailySnapshot]) {
        let codables = snapshots.map { CodableSnapshot(from: $0) }
        if let data = try? JSONEncoder().encode(codables) {
            try? data.write(to: url, options: .atomic)
        }
    }

    @MainActor
    func appendCaloriesToToday(_ delta: Int, settings: AppSettings) {
        guard var snapshots = load(), let last = snapshots.last else { return }
        let updated = DailySnapshot(
            date: last.date, steps: last.steps, weightLb: last.weightLb,
            caloriesEaten: (last.caloriesEaten ?? 0) + delta,
            activeEnergyKcal: last.activeEnergyKcal,
            proteinG: last.proteinG, fatG: last.fatG, carbG: last.carbG
        )
        snapshots[snapshots.count - 1] = updated
        save(snapshots)
    }

    private struct CodableSnapshot: Codable {
        let date: Date
        let steps: Int?
        let weightLb: Double?
        let caloriesEaten: Int?
        let activeEnergyKcal: Int?
        let proteinG: Double?
        let fatG: Double?
        let carbG: Double?
        init(from s: DailySnapshot) {
            self.date = s.date; self.steps = s.steps; self.weightLb = s.weightLb
            self.caloriesEaten = s.caloriesEaten; self.activeEnergyKcal = s.activeEnergyKcal
            self.proteinG = s.proteinG; self.fatG = s.fatG; self.carbG = s.carbG
        }
        func toSnapshot() -> DailySnapshot {
            DailySnapshot(date: date, steps: steps, weightLb: weightLb,
                          caloriesEaten: caloriesEaten, activeEnergyKcal: activeEnergyKcal,
                          proteinG: proteinG, fatG: fatG, carbG: carbG)
        }
    }
}
