import SwiftUI

// MARK: - Ground: the sun wash

/// The tabletop the whole app sits on — a low sun from the upper left washing over the
/// deep cream paper ground. Every screen root uses this instead of `Color(.systemBackground)`.
struct SunWash: View {
    var body: some View {
        ZStack {
            Palette.paperDeep
            RadialGradient(
                colors: [Palette.sunGlow.opacity(0.9), Palette.sunGlow.opacity(0.0)],
                center: UnitPoint(x: 0.10, y: 0.04),
                startRadius: 4,
                endRadius: 480
            )
            LinearGradient(
                colors: [Palette.paperLit.opacity(0.30), .clear],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
        }
        .ignoresSafeArea()
    }
}

// MARK: - Cards: paper with a lit top edge

/// A sheet of paper resting on the tabletop, catching the same upper-left sun as a lit
/// top edge, casting a long soft warm shadow down and to the right.
struct PaperCard: ViewModifier {
    var corner: CGFloat = 16
    var fill: Color = Palette.paper

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(fill)
                    .overlay(
                        RoundedRectangle(cornerRadius: corner, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: [Palette.paperLit.opacity(0.95), .clear],
                                    startPoint: .top, endPoint: .init(x: 0.5, y: 0.55)),
                                lineWidth: 1.5
                            )
                    )
                    .shadow(color: Palette.shadowWarm.opacity(0.32), radius: 11, x: 3, y: 8)
            )
    }
}

extension View {
    func paperCard(corner: CGFloat = 16, fill: Color = Palette.paper) -> some View {
        modifier(PaperCard(corner: corner, fill: fill))
    }
}

