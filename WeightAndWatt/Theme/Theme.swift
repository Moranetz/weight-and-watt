import SwiftUI

enum Theme {
    static let gutter: CGFloat = 20
    static let rowHeight: CGFloat = 64
    static let hairline: CGFloat = 1

    /// The system face, no smaller than 13 points, growing with the phone's text size.
    static func text(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> Font {
        let base = UIFont.monospacedDigitSystemFont(ofSize: max(size, 13), weight: weight)
        return Font(UIFontMetrics(forTextStyle: .body).scaledFont(for: base) as CTFont)
    }
    /// The lettering on the scale's dial.
    static func slab(_ size: CGFloat) -> Font { .custom("Rockwell-Bold", size: size, relativeTo: .title2) }

    static var labelFont: Font { text(16, .medium) }
    static var valueFont: Font { text(20, .bold) }
    static var secondaryFont: Font { text(15) }
    static var titleFont: Font { slab(28) }
}

struct Hairline: View {
    var body: some View {
        Rectangle().fill(Palette.inkFaint.opacity(0.5)).frame(height: Theme.hairline)
    }
}

extension View {
    /// The name of a card, or of a group of cards on the blue.
    func sectionLabel(onField: Bool = false) -> some View {
        font(Theme.slab(19)).foregroundStyle(onField ? Palette.onField : Palette.ink)
    }
}
