import Foundation

/// Display units. Storage and math stay in pounds and kcal; these convert at the edge.
enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case lb, kg
    static let kgPerLb = 0.45359237

    var id: String { rawValue }
    var label: String { rawValue }

    func fromPounds(_ lb: Double) -> Double {
        self == .kg ? lb * Self.kgPerLb : lb
    }

    func toPounds(_ value: Double) -> Double {
        self == .kg ? value / Self.kgPerLb : value
    }
}

enum EnergyUnit: String, CaseIterable, Identifiable, Codable {
    case kcal, kJ
    static let kJPerKcal = 4.184

    var id: String { rawValue }
    var label: String { rawValue }

    func fromKcal(_ kcal: Int) -> Int {
        self == .kJ ? Int((Double(kcal) * Self.kJPerKcal).rounded()) : kcal
    }

    func toKcal(_ value: Int) -> Int {
        self == .kJ ? Int((Double(value) / Self.kJPerKcal).rounded()) : value
    }
}

enum NumberEntry {
    /// Parses what a decimal pad produces. Locales that use a decimal comma type "80,5",
    /// which `Double("80,5")` rejects.
    static func decimal(_ text: String) -> Double? {
        let cleaned = text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(cleaned), value.isFinite else { return nil }
        return value
    }
}
