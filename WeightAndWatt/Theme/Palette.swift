import SwiftUI

/// The bathroom scale from the project's picture: a red scale on blue, a cream dial and a pretzel.
/// Words on the blue are cream. Everything else sits on cream cards in dark brown.
enum Palette {
    // MARK: The blue field
    static let field       = Color(red: 0.043, green: 0.239, blue: 0.847) // #0B3DD8
    static let fieldDeep   = Color(red: 0.016, green: 0.118, blue: 0.471) // #041E78, hard shadows
    static let onField     = Color(red: 1.0, green: 0.976, blue: 0.925)   // #FFF9EC
    static let onFieldSoft = Color(red: 0.863, green: 0.902, blue: 1.0)   // #DCE6FF

    // MARK: Cream cards
    static let paper     = Color(red: 0.988, green: 0.949, blue: 0.875) // #FCF2DF
    static let paperDeep = Color(red: 0.945, green: 0.867, blue: 0.714) // #F1DDB6
    static let paperLit  = Color(red: 1.0, green: 0.976, blue: 0.925)   // #FFF9EC

    // MARK: Words on cream
    static let ink          = Color(red: 0.169, green: 0.078, blue: 0.031) // #2B1408
    static let inkSecondary = Color(red: 0.392, green: 0.255, blue: 0.169) // #64412B
    static let inkFaint     = Color(red: 0.722, green: 0.608, blue: 0.486) // #B89B7C, lines only

    // MARK: The scale and the pretzel
    static let red        = Color(red: 0.847, green: 0.071, blue: 0.086) // #D81216
    static let redDeep    = Color(red: 0.604, green: 0.031, blue: 0.043) // #9A080B
    static let gold       = Color(red: 1.0, green: 0.792, blue: 0.227)   // #FFCA3A
    static let crust      = Color(red: 0.851, green: 0.463, blue: 0.102) // #D9761A
    static let crustLit   = Color(red: 0.965, green: 0.655, blue: 0.263) // #F6A743
    static let crustDeep  = Color(red: 0.478, green: 0.180, blue: 0.031) // #7A2E08

    // MARK: Signals
    static let green = Color(red: 0.090, green: 0.420, blue: 0.200) // #176B33
    static let rust  = Color(red: 0.725, green: 0.063, blue: 0.047) // #B9100C
}
