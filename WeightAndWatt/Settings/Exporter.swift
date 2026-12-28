import Foundation

enum Exporter {
    /// `sample` marks the made-up demo days in the file's name, so they can't be taken for a real record.
    static func csv(_ snapshots: [DailySnapshot], sample: Bool = false) -> URL {
        var rows = ["date,steps,weight_lb,calories_eaten,active_energy_kcal,protein_g,fat_g,carb_g"]
        let df = ISO8601DateFormatter()
        df.formatOptions = [.withFullDate]
        df.timeZone = .current   // the default is UTC, which is the day before for anyone east of London
        for s in snapshots {
            let dateStr = df.string(from: s.date)
            let steps = s.steps.map(String.init) ?? ""
            let w = s.weightLb.map { String(format: "%.2f", $0) } ?? ""
            let c = s.caloriesEaten.map(String.init) ?? ""
            let a = s.activeEnergyKcal.map(String.init) ?? ""
            let p = s.proteinG.map { String(format: "%.1f", $0) } ?? ""
            let f = s.fatG.map { String(format: "%.1f", $0) } ?? ""
            let cb = s.carbG.map { String(format: "%.1f", $0) } ?? ""
            rows.append("\(dateStr),\(steps),\(w),\(c),\(a),\(p),\(f),\(cb)")
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name(sample: sample))
        try? rows.joined(separator: "\n").data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    static func name(sample: Bool) -> String { sample ? "weight-and-watt-sample-data.csv" : "weight-and-watt.csv" }
}
