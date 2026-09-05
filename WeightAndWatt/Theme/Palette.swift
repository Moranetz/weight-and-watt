import SwiftUI

/// THE KITCHEN SCALE IN MORNING LIGHT.
///
/// Round 77's capture (fleet-loop/captures/weight-and-watt/dayone-*.png) measured every
/// screen white with sage ink — L 82–98, C* 0.0–0.9, bar_audit 2.00/4 failing saturation
/// and chrome load on all 8 screens as one architectural defect. This is the replacement
/// world: a warm paper ground lit from the upper left, read by a drawn brass dial (the
/// "watt" meter) and a drawn scale platform (the "weight"). The app's own name is the
/// metaphor; this file just gives it a surface.
///
/// Every value below is measured against the design-by-measurement floor (L >= 60 OR
/// C* >= 14 for anything meant to read as ground/light; see
/// ~/.claude/skills/design-by-measurement/scripts/measure.py) before being used at scale.
/// Dark values (ink, green, brassInk, brassDeep) are used only for text, lines, and small
/// instrument parts — never as a fill large enough to drag the screen average down.
enum Palette {
    // MARK: Ground — warm cream paper, never white. #ECD5A6, L 86.1 / C* 26.2.
    static let paper      = Color(red: 0.925, green: 0.835, blue: 0.651)
    // A half-step deeper cream for panels that should recede behind the paper ground
    // (empty states, the dial's digit window). #E3C384, L 80.2 / C* 36.0.
    static let paperDeep  = Color(red: 0.890, green: 0.765, blue: 0.518)
    // A half-step lighter wash for surfaces that catch the light directly — banners,
    // the dial's specular highlight, a card's lit top edge. #F7EACB, L 93.0 / C* 16.7.
    static let paperLit   = Color(red: 0.969, green: 0.918, blue: 0.796)
    // The sun itself — used only as a gradient stop, never a fill. #FCE9C0, L 92.9 / C* 22.3.
    static let sunGlow     = Color(red: 0.988, green: 0.914, blue: 0.753)
    // Warm shadow tint (never pure black) for the long soft shadows under cards.
    // #B8935C, L 63.2 / C* 34.9 — used at low opacity only.
    static let shadowWarm  = Color(red: 0.722, green: 0.576, blue: 0.361)

    // MARK: Ink — warm dark brown, replaces Color.primary/.secondary everywhere.
    // #46351F, L 23.5 / C* 17.3.
    static let ink          = Color(red: 0.275, green: 0.208, blue: 0.122)
    // #7A6244, L 43.2 / C* 21.4.
    static let inkSecondary = Color(red: 0.478, green: 0.384, blue: 0.267)
    // #9C835F, L 56.2 / C* 23.4 — faintest ink, for hairlines and dividers.
    static let inkFaint     = Color(red: 0.612, green: 0.514, blue: 0.373)

    // MARK: Brass — the one warm accent, joined to the sage green. Field + ink pair.
    static let brassField = Color(red: 0.906, green: 0.784, blue: 0.533) // #E7C888 L 81.9 C* 36.1
    static let brassMid   = Color(red: 0.780, green: 0.604, blue: 0.294) // #C79A4B L 66.3 C* 47.7
    static let brassDeep  = Color(red: 0.549, green: 0.392, blue: 0.137) // #8C6423 L 45.4 C* 42.6
    static let brassInk   = Color(red: 0.361, green: 0.247, blue: 0.078) // #5C3F14 L 29.1 C*
    /// The warning ink. Fleet round 114 (2026-09-05): this world had no red at all, so a refused
    /// permission had no voice available to it. A rust in the paper world's own warm family,
    /// hue 16 at lightness 18, which measures APCA Lc 76.4 on the paper against the plain ink's
    /// 73.7, so it is the most legible thing on the page as well as the only red.
    static let rustInk    = Color(red: 0.325, green: 0.114, blue: 0.035) // #531D09 Lc 76.4 on paper 31.3

    // MARK: Green — sage deepened to a real, saturated colour. Field + ink pair.
    // Field: a pale minty wash for chips/backgrounds. #D3E3C6, L 88.4 / C* 16.2.
    static let greenField = Color(red: 0.827, green: 0.890, blue: 0.776)
    // Ink: the deepened accent itself — replaces the old flat sage (C* ~6) that read
    // as achromatic on white. #235C38, L 34.6 / C* 31.8.
    static let green      = Color(red: 0.137, green: 0.361, blue: 0.220)
    static let greenDeep  = Color(red: 0.086, green: 0.247, blue: 0.149) // #163F26

    // MARK: Warm alert — replaces raw system red/orange, which clashed with the paper world.
    static let rust = Color(red: 0.651, green: 0.263, blue: 0.114) // #A6431D L 41.6 C* 57.1
}
