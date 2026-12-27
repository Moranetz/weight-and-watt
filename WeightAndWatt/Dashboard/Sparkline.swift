import SwiftUI

struct Sparkline: View {
    let values: [Double?]
    var lineWidth: CGFloat = 1.0
    var fill: Bool = false

    var body: some View {
        GeometryReader { geo in
            let cleaned = values.map { $0 ?? .nan }
            let valid = cleaned.filter { !$0.isNaN }
            guard let lo = valid.min(), let hi = valid.max(), hi > lo else {
                return AnyView(
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                    }
                    .stroke(Palette.inkSecondary.opacity(0.3), lineWidth: lineWidth)
                )
            }
            let w = geo.size.width
            let h = geo.size.height
            let stepX = w / CGFloat(max(values.count - 1, 1))

            let path = Path { p in
                var started = false
                for (i, v) in cleaned.enumerated() {
                    guard !v.isNaN else { continue }
                    let x = CGFloat(i) * stepX
                    let norm = (v - lo) / (hi - lo)
                    let y = h - CGFloat(norm) * h
                    if !started {
                        p.move(to: CGPoint(x: x, y: y))
                        started = true
                    } else {
                        p.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }

            return AnyView(
                ZStack {
                    if fill {
                        path
                            .strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                            .fill(Palette.ink.opacity(0.85))
                        path
                            .closeSubpathToBottom(width: w, height: h)
                            .fill(LinearGradient(
                                colors: [Palette.ink.opacity(0.10), Palette.ink.opacity(0.0)],
                                startPoint: .top, endPoint: .bottom))
                    } else {
                        path
                            .stroke(Palette.ink.opacity(0.85),
                                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                    }
                }
            )
        }
    }
}

struct CalGapBars: View {
    let gaps: [Int]
    var todayIndex: Int = -1
    var onTap: ((Int) -> Void)? = nil

    private var voSummary: String {
        let deficitDays = gaps.filter { $0 <= 0 }.count
        let surplusDays = gaps.count - deficitDays
        return "Cal gap chart, \(gaps.count) days. \(deficitDays) under target, \(surplusDays) over."
    }

    var body: some View {
        GeometryReader { geo in
            let count = max(gaps.count, 1)
            let barW = max(geo.size.width / CGFloat(count) - 1, 1)
            let absMax = max(CGFloat(gaps.map { abs($0) }.max() ?? 1), 1)
            let mid = geo.size.height / 2

            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(Palette.ink.opacity(0.18))
                    .frame(height: Theme.hairline)
                    .offset(y: mid - Theme.hairline / 2)

                HStack(alignment: .center, spacing: 1) {
                    ForEach(Array(gaps.enumerated()), id: \.offset) { i, g in
                        let h = (CGFloat(abs(g)) / absMax) * (geo.size.height / 2) * 0.9
                        let isToday = i == todayIndex
                        let surplusFill: Color = isToday ? Palette.ink.opacity(0.85) : Palette.ink.opacity(0.35)
                        let deficitFill: Color = isToday ? Color.accentColor : Color.accentColor.opacity(0.85)
                        VStack(spacing: 0) {
                            if g > 0 {
                                Rectangle()
                                    .fill(surplusFill)
                                    .frame(width: isToday ? barW + 2 : barW, height: max(h, 1))
                                Color.clear.frame(width: barW, height: max(h, 1))
                            } else {
                                Color.clear.frame(width: barW, height: max(h, 1))
                                Rectangle()
                                    .fill(deficitFill)
                                    .frame(width: isToday ? barW + 2 : barW, height: max(h, 1))
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard let onTap else { return }
                let stepW = geo.size.width / CGFloat(count)
                let idx = max(0, min(count - 1, Int(location.x / stepW)))
                Haptics.tap()
                onTap(idx)
            }
            .accessibilityElement()
            .accessibilityLabel(voSummary)
            // A single bar can't be tapped with VoiceOver, so the last week is offered as actions.
            .accessibilityActions {
                if let onTap {
                    ForEach(0..<min(7, gaps.count), id: \.self) { back in
                        Button(back == 0 ? "Edit today" : back == 1 ? "Edit yesterday" : "Edit \(back) days ago") {
                            onTap(gaps.count - 1 - back)
                        }
                    }
                }
            }
        }
    }
}

private extension Path {
    func closeSubpathToBottom(width: CGFloat, height: CGFloat) -> Path {
        var p = self
        p.addLine(to: CGPoint(x: width, y: height))
        p.addLine(to: CGPoint(x: 0, y: height))
        p.closeSubpath()
        return p
    }
}
