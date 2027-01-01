import SwiftUI

/// The blue every screen sits on.
struct BlueField: View {
    var body: some View { Palette.field.ignoresSafeArea() }
}

/// A cream card with a hard shadow. The shadow is on the shape, so the words never get one.
struct PaperCard: ViewModifier {
    var corner: CGFloat = 16
    var fill: Color = Palette.paper

    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: corner, style: .continuous)
                .fill(fill)
                .shadow(color: Palette.fieldDeep, radius: 0, x: 4, y: 5)
        )
    }
}

extension View {
    func paperCard(corner: CGFloat = 16, fill: Color = Palette.paper) -> some View {
        modifier(PaperCard(corner: corner, fill: fill))
    }
}

/// The one yellow button on a screen.
struct GoldButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.slab(19))
            .multilineTextAlignment(.center)
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .paperCard(corner: 14, fill: Palette.gold)
            .offset(y: configuration.isPressed ? 3 : 0)
            .contentShape(Rectangle())
    }
}

// MARK: - The pretzel

/// One rope of dough in a unit square: from the left end, round both loops, to the right end.
struct PretzelShape: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var s = Path()
        s.move(to: p(0.25, 0.80))
        s.addCurve(to: p(0.60, 0.40), control1: p(0.34, 0.65), control2: p(0.53, 0.55))
        s.addCurve(to: p(0.83, 0.14), control1: p(0.66, 0.24), control2: p(0.73, 0.11))
        s.addCurve(to: p(0.83, 0.68), control1: p(0.99, 0.19), control2: p(0.97, 0.49))
        s.addCurve(to: p(0.50, 0.90), control1: p(0.74, 0.81), control2: p(0.62, 0.90))
        s.addCurve(to: p(0.17, 0.68), control1: p(0.38, 0.90), control2: p(0.26, 0.81))
        s.addCurve(to: p(0.17, 0.14), control1: p(0.03, 0.49), control2: p(0.01, 0.19))
        s.addCurve(to: p(0.40, 0.40), control1: p(0.27, 0.11), control2: p(0.34, 0.24))
        s.addCurve(to: p(0.75, 0.80), control1: p(0.47, 0.55), control2: p(0.66, 0.65))
        return s
    }
}

struct Pretzel: View {
    var width: CGFloat
    var body: some View {
        Canvas { ctx, size in
            let rope = PretzelShape().path(in: CGRect(origin: .zero, size: size).insetBy(dx: size.width * 0.04, dy: size.height * 0.02))
            let w = size.width
            func lay(_ width: CGFloat, _ c: Color, dx: CGFloat = 0, dy: CGFloat = 0) {
                ctx.stroke(rope.offsetBy(dx: dx * w, dy: dy * w), with: .color(c),
                           style: StrokeStyle(lineWidth: width * w, lineCap: .round, lineJoin: .round))
            }
            lay(0.155, Palette.ink.opacity(0.28), dx: 0.025, dy: 0.03)
            // The whole rope first, then the strands that cross on top again. Their cut ends are square
            // and lie on the same strand, so no seam shows. Only the real ends of the dough are round.
            func dough(_ from: CGFloat, _ to: CGFloat, _ cap: CGLineCap, tip: CGPoint? = nil) {
                let layers: [(CGFloat, Color, CGFloat)] = [(0.155, Palette.crustDeep, 0), (0.125, Palette.crust, 0), (0.04, Palette.crustLit, -0.025)]
                for (width, color, lift) in layers {
                    ctx.stroke(rope.trimmedPath(from: from, to: to).offsetBy(dx: lift * w * 0.5, dy: lift * w), with: .color(color),
                               style: StrokeStyle(lineWidth: width * w, lineCap: cap, lineJoin: .round))
                    if let tip {
                        let d = width * w, at = CGPoint(x: tip.x + lift * w * 0.5, y: tip.y + lift * w)
                        ctx.fill(Path(ellipseIn: CGRect(x: at.x - d / 2, y: at.y - d / 2, width: d, height: d)), with: .color(color))
                    }
                }
            }
            dough(0, 1, .round)
            dough(0, 0.13, .butt, tip: rope.trimmedPath(from: 0, to: 0.0005).currentPoint)
            dough(0.80, 1, .butt, tip: rope.currentPoint)
            for i in 0..<34 {
                let t = 0.03 + 0.94 * Double(i) / 33
                guard let at = rope.trimmedPath(from: 0, to: t).currentPoint else { continue }
                let side = CGFloat([0.03, -0.035, 0.0, 0.04, -0.015][i % 5]) * w, g = w * 0.026
                var grain = ctx
                grain.translateBy(x: at.x + side, y: at.y - side * 0.6)
                grain.rotate(by: .degrees(Double(i * 37 % 90)))
                grain.fill(Path(CGRect(x: -g / 2, y: -g / 2, width: g, height: g)), with: .color(.white))
            }
        }
        .frame(width: width, height: width * 0.86)
        .accessibilityHidden(true)
    }
}

// MARK: - The bathroom scale

/// The dial says how the latest weigh-in moved. The pretzel is on it when that's mostly water.
struct BathroomScale: View {
    var top: String
    var bottom: String
    var pretzel: Bool
    /// For a picture that is drawn once, like the icon or a widget.
    var still = false
    @State private var landed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .top) {
                Canvas { ctx, size in draw(ctx, size) }
                VStack(spacing: 0) {
                    Text(top).font(.custom("Rockwell-Bold", fixedSize: w * (bottom.isEmpty ? 0.17 : 0.112))).foregroundStyle(Palette.red)
                    if !bottom.isEmpty { Text(bottom).font(.custom("Rockwell-Bold", fixedSize: w * 0.06)).foregroundStyle(Palette.ink) }
                }
                .lineLimit(1).minimumScaleFactor(0.5)
                .frame(width: w * 0.66)
                .position(x: w / 2, y: h * 0.262)
                if pretzel {
                    Pretzel(width: w * 0.60)
                        .rotationEffect(.degrees(-6))
                        .position(x: w / 2, y: h * 0.675)
                        .offset(y: landed || reduceMotion || still ? 0 : -h * 0.5)
                        .opacity(landed || reduceMotion || still ? 1 : 0)
                        .onAppear { withAnimation(.spring(response: 0.45, dampingFraction: 0.55).delay(0.15)) { landed = true } }
                        .onDisappear { landed = false }
                }
            }
        }
        .aspectRatio(1.02, contentMode: .fit)
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let w = size.width, h = size.height
        func box(_ x: CGFloat, _ y: CGFloat, _ bw: CGFloat, _ bh: CGFloat, _ r: CGFloat) -> Path {
            Path(roundedRect: CGRect(x: x * w, y: y * h, width: bw * w, height: bh * h), cornerRadius: r * w, style: .continuous)
        }
        // body, with its side showing underneath
        ctx.fill(box(0.045, 0.045, 0.95, 0.95, 0.11), with: .color(Palette.fieldDeep))
        ctx.fill(box(0.01, 0.05, 0.95, 0.93, 0.11), with: .color(Palette.redDeep))
        ctx.fill(box(0.01, 0.005, 0.95, 0.93, 0.11), with: .color(Palette.red))
        // dial: an arch in a brown surround
        func arch(_ inset: CGFloat) -> Path {
            var p = Path()
            let l = (0.10 + inset) * w, r = (0.87 - inset) * w, b = (0.380 - inset * 0.7) * h, t = (0.045 + inset) * h
            p.move(to: CGPoint(x: l, y: b))
            p.addLine(to: CGPoint(x: l, y: t + 0.13 * h))
            p.addQuadCurve(to: CGPoint(x: r, y: t + 0.13 * h), control: CGPoint(x: (l + r) / 2, y: t - 0.10 * h))
            p.addLine(to: CGPoint(x: r, y: b)); p.closeSubpath()
            return p
        }
        ctx.fill(arch(0), with: .color(Palette.crustDeep))
        ctx.fill(arch(0.03), with: .color(Palette.paperLit))
        for i in 0...24 {
            let t = CGFloat(i) / 24, l = 0.17 * w, r = 0.80 * w, y = 0.185 * h, c = -0.01 * h
            let x = l + (r - l) * t
            let q = (1 - t) * (1 - t) * y + 2 * (1 - t) * t * c + t * t * y
            let long = i % 4 == 0
            var tick = Path(); tick.move(to: CGPoint(x: x, y: q)); tick.addLine(to: CGPoint(x: x, y: q + (long ? 0.026 : 0.015) * h))
            ctx.stroke(tick, with: .color(Palette.ink), lineWidth: long ? 2 : 1)
        }
        // gold trim and the ridged plate
        ctx.fill(box(0.10, 0.392, 0.77, 0.012, 0.005), with: .color(Palette.gold))
        ctx.fill(box(0.08, 0.425, 0.81, 0.475, 0.05), with: .color(Palette.crustDeep))
        ctx.fill(box(0.095, 0.438, 0.78, 0.449, 0.04), with: .color(Palette.paper))
        for i in 0..<11 {
            ctx.fill(box(0.155 + CGFloat(i) * 0.064, 0.475, 0.012, 0.375, 0.006), with: .color(Palette.paperDeep))
        }
    }
}

// MARK: - Today's food against the target and what you burn

/// One bar from zero. Filled up to what's eaten, with a mark at the target and the end at what you burn.
struct FoodBar: View {
    var eaten: Int
    var target: Int
    var burn: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, most = Double(max(eaten, burn, target, 1))
            let x: (Int) -> CGFloat = { w * CGFloat(Double(max($0, 0)) / most) }
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6).fill(Palette.paperDeep)
                UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 6)
                    .fill(Palette.green).frame(width: x(min(eaten, target)))
                if eaten > target {
                    Rectangle().fill(Palette.red).frame(width: x(eaten) - x(target)).offset(x: x(target))
                }
                Rectangle().fill(Palette.ink).frame(width: 3, height: 40).offset(x: min(x(target), w - 3) - 1)
            }
        }
        .frame(height: 28)
        .padding(.vertical, 6)
        .accessibilityHidden(true)
    }
}
