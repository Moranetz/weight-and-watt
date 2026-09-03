import SwiftUI

enum WeightUnit: String, CaseIterable, Identifiable, Codable {
    case lb, kg
    var id: String { rawValue }
    var label: String { rawValue }
}

enum EnergyUnit: String, CaseIterable, Identifiable, Codable {
    case kcal, kJ
    var id: String { rawValue }
    var label: String { rawValue }
}

enum TrendStyle: String, CaseIterable, Identifiable, Codable {
    case sparkline, bars, raw
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
}

enum CardShape: String, CaseIterable, Identifiable, Codable {
    case rounded, soft, square
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var radius: CGFloat {
        switch self {
        case .rounded: return 16
        case .soft:    return 6
        case .square:  return 0
        }
    }
}

enum ActivityLevel: String, CaseIterable, Identifiable, Codable {
    case sedentary, active, athlete
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    /// g protein per kg bodyweight, per peer-reviewed deficit literature
    var proteinPerKg: Double {
        switch self {
        case .sedentary: return 1.2  // PROT-AGE / general DRI floor
        case .active:    return 1.6  // Hector & Phillips, ISSN — deficit floor
        case .athlete:   return 2.2  // Helms et al. — lean trained cutting
        }
    }
}

enum Density: String, CaseIterable, Identifiable, Codable {
    case compact, comfortable, roomy
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var rowHeight: CGFloat {
        switch self {
        case .compact:     return 60
        case .comfortable: return 72
        case .roomy:       return 84
        }
    }
}

enum AccentChoice: String, CaseIterable, Identifiable, Codable {
    case ink, sage, slate, ember, plum
    var id: String { rawValue }
    var label: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .ink:   return Palette.ink
        // Round 77 measured this at C* well under 1 — achromatic sage on white read as
        // "no soul." Deepened to a real, saturated green (#235C38, L 34.6 / C* 31.8) so
        // it carries as a field-and-ink accent rather than a grey tint. See Palette.swift.
        case .sage:  return Palette.green
        case .slate: return Color(red: 0.36, green: 0.45, blue: 0.55)
        case .ember: return Color(red: 0.78, green: 0.42, blue: 0.30)
        case .plum:  return Color(red: 0.45, green: 0.32, blue: 0.50)
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("weightUnit") private var weightUnitRaw: String = WeightUnit.lb.rawValue
    @AppStorage("energyUnit") private var energyUnitRaw: String = EnergyUnit.kcal.rawValue
    @AppStorage("trendStyle") private var trendStyleRaw: String = TrendStyle.sparkline.rawValue
    @AppStorage("accent")     private var accentRaw: String = AccentChoice.sage.rawValue
    @AppStorage("smoothingDays") var smoothingDays: Int = 7
    @AppStorage("stepGoal") var stepGoal: Int = 8000
    @AppStorage("demoMode") var demoMode: Bool = true
    @AppStorage("dailyDeficitTarget") var dailyDeficitTarget: Int = 240
    @AppStorage("dayCutoffHour") var dayCutoffHour: Int = 0
    @AppStorage("showMacros") var showMacros: Bool = true
    // 1.6 g protein/kg bodyweight — lower bound of the protective range during caloric deficit
    // when paired with resistance training. Source: Hector & Phillips (Int J Sport Nutr Exerc
    // Metab, 2018) and ISSN Position Stand (Jäger et al., 2017). Verified against PubMed 2026-05-14.
    @AppStorage("proteinPerKg") var proteinPerKg: Double = 1.6
    @AppStorage("paused") var paused: Bool = false
    @AppStorage("activityRaw") private var activityRaw: String = ActivityLevel.active.rawValue
    @AppStorage("onboardingComplete") var onboardingComplete: Bool = false

    var activity: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .active }
        set { activityRaw = newValue.rawValue; proteinPerKg = newValue.proteinPerKg; objectWillChange.send() }
    }
    @AppStorage("reminderEnabled") var reminderEnabled: Bool = false
    @AppStorage("reminderHour") var reminderHour: Int = 8
    @AppStorage("cardShapeRaw") private var cardShapeRaw: String = CardShape.rounded.rawValue
    @AppStorage("densityRaw")   private var densityRaw:   String = Density.comfortable.rawValue

    var cardShape: CardShape {
        get { CardShape(rawValue: cardShapeRaw) ?? .rounded }
        set { cardShapeRaw = newValue.rawValue; objectWillChange.send() }
    }
    var density: Density {
        get { Density(rawValue: densityRaw) ?? .comfortable }
        set { densityRaw = newValue.rawValue; objectWillChange.send() }
    }

    var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .lb }
        set { weightUnitRaw = newValue.rawValue; objectWillChange.send() }
    }
    var energyUnit: EnergyUnit {
        get { EnergyUnit(rawValue: energyUnitRaw) ?? .kcal }
        set { energyUnitRaw = newValue.rawValue; objectWillChange.send() }
    }
    var trendStyle: TrendStyle {
        get { TrendStyle(rawValue: trendStyleRaw) ?? .sparkline }
        set { trendStyleRaw = newValue.rawValue; objectWillChange.send() }
    }
    var accent: AccentChoice {
        get { AccentChoice(rawValue: accentRaw) ?? .sage }
        set { accentRaw = newValue.rawValue; objectWillChange.send() }
    }
}
