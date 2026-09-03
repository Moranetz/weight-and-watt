import SwiftUI

enum Theme {
    static let gutter: CGFloat = 20
    static let rowHeight: CGFloat = 76
    static let hairline: CGFloat = 0.5
    static let sectionTop: CGFloat = 32
    static let sectionBottom: CGFloat = 28
    static let blockGap: CGFloat = 20

    static let labelFont      = Font.system(size: 15, weight: .regular, design: .default)
    static let valueFont      = Font.system(size: 19, weight: .regular, design: .default).monospacedDigit()
    static let secondaryFont  = Font.system(size: 14, weight: .regular, design: .default).monospacedDigit()
    static let sectionFont    = Font.system(size: 12, weight: .medium, design: .default)
    static let titleFont      = Font.system(size: 28, weight: .semibold, design: .default)
    static let heroFont       = Font.system(size: 52, weight: .light, design: .default).monospacedDigit()
}

struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(Palette.inkFaint.opacity(0.32))
            .frame(height: Theme.hairline)
    }
}

extension View {
    func sectionLabel() -> some View {
        self
            .font(Theme.sectionFont)
            .tracking(0.8)
            .foregroundStyle(Palette.inkSecondary)
            .textCase(.uppercase)
    }
}
