import Foundation

/// The day's calorie target: maintenance less the chosen deficit, with a minimum.
///
/// The deficit setting goes to 1,000 whatever the maintenance estimate is, so a small
/// person, or anyone who logs only part of what they eat, could be handed a target of a
/// few hundred calories. Eating under 1,200 is something to plan with a doctor.
enum CalorieTarget {
    static let minimum = 1200

    static func daily(maintenance: Int, deficit: Int) -> Int {
        max(minimum, maintenance - max(0, deficit))
    }

    static func isHeld(maintenance: Int, deficit: Int) -> Bool {
        maintenance - max(0, deficit) < minimum
    }
}
