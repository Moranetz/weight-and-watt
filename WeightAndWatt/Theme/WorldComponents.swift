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

// MARK: - The watt meter: a drawn brass dial

/// The "watt" half of the app's own name — a hand-drawn instrument face. The number in
/// the digit window is the maintenance estimate; the needle sweeping the brass arc reads
/// today's calorie balance against target, the same way a utility meter reads load.
struct BrassDialGauge: View {
    /// -1 = fully under target, 0 = on target, +1 = fully over target. Clamped.
    var needleFraction: Double
    var centerValue: String
    var centerUnit: String
    var isCalibrating: Bool = false
    var underLabel: String = "under"
    var overLabel: String = "over"

    private let halfSweep: Double = 62 // degrees either side of vertical
    private let tickCount = 9

    var body: some View {
        GeometryReader { geo in
            // The diameter is driven by WIDTH only and clamped well under the given
            // height — the earlier version let a width-driven diameter exceed its own
            // frame's height and bled the dial into the footer text below it.
            let d = min(geo.size.width * 0.66, geo.size.height * 0.86)
            let cx = geo.size.width / 2
            let cy = d / 2 + 6

            ZStack {
                plate(d: d, cx: cx, cy: cy)
                ticksAndLabels(d: d, cx: cx, cy: cy)
                needle(d: d, cx: cx, cy: cy)
                hub(d: d, cx: cx, cy: cy)
                readout(d: d, cx: cx, cy: cy)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
        }
        .clipped()
    }

    private func point(cx: CGFloat, cy: CGFloat, radius: CGFloat, degreesFromVertical deg: Double) -> CGPoint {
        let r = deg * .pi / 180
        return CGPoint(x: cx + radius * CGFloat(sin(r)), y: cy - radius * CGFloat(cos(r)))
    }

    private func plate(d: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [Palette.brassLightStop, Palette.brassMid, Palette.brassDeep],
                                   center: UnitPoint(x: 0.32, y: 0.28),
                                   startRadius: 2, endRadius: d * 0.62)
                )
                .overlay(Circle().stroke(Palette.brassInk.opacity(0.55), lineWidth: 1.5))
            // specular highlight — the low sun catching the metal from the upper left
            Ellipse()
                .fill(Palette.paperLit.opacity(0.38))
                .frame(width: d * 0.42, height: d * 0.22)
                .rotationEffect(.degrees(-28))
                .offset(x: -d * 0.14, y: -d * 0.20)
                .mask(Circle())
            // the inner rim, one shade darker, where the digit window sits
            Circle()
                .fill(Palette.paperDeep)
                .frame(width: d * 0.62, height: d * 0.62)
                .overlay(Circle().stroke(Palette.brassInk.opacity(0.4), lineWidth: 1))
                .offset(y: d * 0.02)
        }
        .frame(width: d, height: d)
        .position(x: cx, y: cy)
    }

    private func ticksAndLabels(d: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        ZStack {
            ForEach(0..<tickCount, id: \.self) { i in
                let t = Double(i) / Double(tickCount - 1) // 0...1
                let deg = -halfSweep + t * (halfSweep * 2)
                let major = i == 0 || i == tickCount - 1 || i == tickCount / 2
                let p1 = point(cx: cx, cy: cy, radius: d * (major ? 0.435 : 0.455), degreesFromVertical: deg)
                let p2 = point(cx: cx, cy: cy, radius: d * 0.485, degreesFromVertical: deg)
                Path { p in
                    p.move(to: p1)
                    p.addLine(to: p2)
                }
                .stroke(Palette.brassInk.opacity(major ? 0.75 : 0.45), lineWidth: major ? 2 : 1)
            }
            Text(underLabel.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Palette.brassInk.opacity(0.8))
                .position(point(cx: cx, cy: cy, radius: d * 0.36, degreesFromVertical: -halfSweep - 6))
            Text(overLabel.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.6)
                .foregroundStyle(Palette.brassInk.opacity(0.8))
                .position(point(cx: cx, cy: cy, radius: d * 0.36, degreesFromVertical: halfSweep + 6))
        }
    }

    private func needle(d: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        let frac = isCalibrating ? 0 : max(-1, min(1, needleFraction))
        let deg = frac * halfSweep
        let tip = point(cx: cx, cy: cy, radius: d * 0.40, degreesFromVertical: deg)
        let tail = point(cx: cx, cy: cy, radius: d * 0.08, degreesFromVertical: deg + 180)
        return Path { p in
            p.move(to: tail)
            p.addLine(to: tip)
        }
        .stroke(isCalibrating ? Palette.inkFaint : Palette.ink,
                style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        .shadow(color: Palette.ink.opacity(0.25), radius: 1, x: 0.5, y: 1)
        .animation(.spring(response: 0.6, dampingFraction: 0.75), value: needleFraction)
    }

    private func hub(d: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [Palette.brassLightStop, Palette.brassDeep],
                                  center: .topLeading, startRadius: 0, endRadius: d * 0.045))
            .overlay(Circle().stroke(Palette.brassInk.opacity(0.6), lineWidth: 1))
            .frame(width: d * 0.09, height: d * 0.09)
            .position(x: cx, y: cy)
    }

    private func readout(d: CGFloat, cx: CGFloat, cy: CGFloat) -> some View {
        VStack(spacing: 0) {
            if isCalibrating {
                Text("—")
                    .font(.system(size: d * 0.16, weight: .light, design: .serif).monospacedDigit())
                    .foregroundStyle(Palette.inkSecondary)
            } else {
                HStack(alignment: .lastTextBaseline, spacing: 3) {
                    Text(centerValue)
                        .font(.system(size: d * 0.155, weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle(Palette.ink)
                    Text(centerUnit)
                        .font(.system(size: d * 0.045, weight: .regular).monospacedDigit())
                        .foregroundStyle(Palette.inkSecondary)
                }
            }
        }
        .position(x: cx, y: cy + d * 0.22)
    }
}

private extension Palette {
    static let brassLightStop = Color(red: 0.965, green: 0.90, blue: 0.72)
}

// MARK: - The weight scale: a drawn platform

/// The "weight" half of the app's own name. A flattened brass-rimmed platform, feet
/// touching the tabletop — sits behind a weigh-in entry or under the weight trend line.
struct ScalePlatform: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                RoundedRectangle(cornerRadius: h * 0.32, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.paperLit, Palette.paper],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(
                        RoundedRectangle(cornerRadius: h * 0.32, style: .continuous)
                            .stroke(Palette.brassMid, lineWidth: 1.5)
                    )
                    .shadow(color: Palette.shadowWarm.opacity(0.28), radius: 8, x: 2, y: 6)

                // Tread marks near the two ends only — the middle stays clear for
                // whatever reading sits on the platform (a number, a sparkline).
                HStack {
                    treadCluster
                    Spacer()
                    treadCluster
                }
                .padding(.horizontal, w * 0.10)
                .padding(.vertical, h * 0.30)

                HStack {
                    foot
                    Spacer()
                    foot
                }
                .padding(.horizontal, w * 0.08)
                .offset(y: h * 0.5 - 3)
            }
        }
    }

    private var treadCluster: some View {
        HStack(spacing: 3) {
            Capsule().fill(Palette.brassMid.opacity(0.28)).frame(width: 1.5)
            Capsule().fill(Palette.brassMid.opacity(0.28)).frame(width: 1.5)
        }
    }

    private var foot: some View {
        Circle()
            .fill(RadialGradient(colors: [Palette.brassMid, Palette.brassDeep],
                                  center: .topLeading, startRadius: 0, endRadius: 8))
            .frame(width: 9, height: 9)
    }
}

// MARK: - The ledger strip

/// A torn/perforated paper strip — the calorie ledger. Used behind the day's cal-gap
/// reading and the calorie entry sheet.
struct PerforatedTopEdge: Shape {
    var teeth: Int = 16
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let step = rect.width / CGFloat(teeth)
        let amp: CGFloat = 5
        p.move(to: CGPoint(x: 0, y: amp))
        for i in 0..<teeth {
            let x0 = CGFloat(i) * step
            let xm = x0 + step / 2
            let x1 = x0 + step
            p.addLine(to: CGPoint(x: xm, y: 0))
            p.addLine(to: CGPoint(x: x1, y: amp))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.addLine(to: CGPoint(x: 0, y: rect.height))
        p.closeSubpath()
        return p
    }
}

struct LedgerBackground: View {
    var ruleCount: Int = 3
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                PerforatedTopEdge()
                    .fill(Palette.paperLit)
                    .shadow(color: Palette.shadowWarm.opacity(0.30), radius: 9, x: 2, y: 7)
                VStack(spacing: max((geo.size.height - 44) / CGFloat(max(ruleCount, 1)), 14)) {
                    ForEach(0..<ruleCount, id: \.self) { _ in
                        Rectangle().fill(Palette.inkFaint.opacity(0.22)).frame(height: 1)
                    }
                }
                .padding(.top, 30)
                .padding(.horizontal, 4)
            }
        }
    }
}
