import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var demoSnapshots: [DailySnapshot] = MockData.thirtyDays()
    @State private var showingSettings = false
    @State private var showingWeighIn = false
    @State private var showingCalories = false

    private var snapshots: [DailySnapshot] {
        settings.demoMode ? demoSnapshots : health.snapshots
    }

    private var today: DailySnapshot? { snapshots.last }
    private var trend: TrendComputation {
        Trend.compute(snapshots, window: settings.smoothingDays)
    }

    private var calorieTarget: Int { trend.estimatedTDEE - settings.dailyDeficitTarget }
    private var calorieGapToday: Int { (today?.caloriesEaten ?? 0) - calorieTarget }
    private var showEmptyState: Bool {
        !settings.demoMode && (snapshots.isEmpty || !health.hasAnyData)
    }

    private var weeklyWeightDelta: Double {
        let smoothed = trend.smoothedWeights.compactMap { $0 }
        guard smoothed.count >= 8 else { return 0 }
        return smoothed.last! - smoothed[smoothed.count - 8]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                header
                if showEmptyState {
                    emptyState
                } else {
                    calGapHero
                    todayCard
                    weightTrend
                    maintenanceHero
                    projectedRow
                }
                Spacer(minLength: 60)
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(health)
        }
        .sheet(isPresented: $showingWeighIn) {
            WeighInSheet { newWeight in
                logWeight(newWeight)
            }
            .presentationDetents([.height(280)])
        }
        .sheet(isPresented: $showingCalories) {
            CaloriesSheet(current: today?.caloriesEaten ?? 0) { newCals in
                logCalories(newCals)
            }
            .presentationDetents([.height(280)])
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && !settings.demoMode {
                Task { await health.refresh() }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Text("Connect Apple Health")
                .font(.system(size: 24, weight: .light, design: .serif))
            Text("Setpoint reads your steps, weight, and dietary energy from Health to compute your real maintenance number.")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                Task { await health.requestAuthorization() }
            } label: {
                Text(authButtonLabel)
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.top, 4)
            if let err = health.lastError {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.7))
                    .padding(.horizontal, 32)
            }
            Button("Use demo data") {
                settings.demoMode = true
            }
            .font(Theme.secondaryFont)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private var authButtonLabel: String {
        switch health.auth {
        case .unknown: return "Connect Health"
        case .requesting: return "Requesting…"
        case .authorized: return health.isLoading ? "Loading…" : "Refresh"
        case .denied: return "Open Settings"
        case .unavailable: return "Health unavailable"
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Date(), format: .dateTime.weekday(.wide).month(.abbreviated).day())
                .font(Theme.titleFont)
            Spacer()
            Button { showingSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 20)
        .padding(.bottom, 28)
    }

    // MARK: - Cal gap hero

    private var calGapHero: some View {
        let gap = calorieGapToday
        let absGap = abs(gap)
        let signed = gap >= 0 ? "+\(energyDisplay(absGap))" : "−\(energyDisplay(absGap))"
        let inDeficit = gap <= 0
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Cal gap")
                    .sectionLabel()
                Spacer()
                Text("eaten − target")
                    .sectionLabel()
            }
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(signed)
                    .font(.system(size: 56, weight: .light, design: .serif).monospacedDigit())
                    .foregroundStyle(inDeficit ? Color.accentColor : .primary)
                Text(inDeficit ? "under" : "over")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(energyDisplay(today?.caloriesEaten ?? 0)) / \(energyDisplay(calorieTarget))")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(.secondary)
            }
            CalGapBars(gaps: dailyGaps)
                .frame(height: 96)
                .padding(.top, 4)
            HStack {
                Text("30 d")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.6))
                Spacer()
                Text("today")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.6))
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    // MARK: - Today card

    private var todayCard: some View {
        VStack(spacing: 0) {
            todayRow(label: "Steps",
                     value: today?.steps.map { "\($0.formatted())" } ?? "—",
                     trailing: AnyView(stepsTrailing),
                     action: nil)
            cardDivider
            todayRow(label: "Weigh-in",
                     value: weightString(today?.weightLb),
                     trailing: AnyView(weightTrailing),
                     action: { showingWeighIn = true })
            cardDivider
            todayRow(label: "Calories",
                     value: caloriesString(today?.caloriesEaten),
                     trailing: AnyView(caloriesTrailing),
                     action: { showingCalories = true })
        }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.06))
            .frame(height: Theme.hairline)
            .padding(.leading, 18)
    }

    private var stepsTrailing: some View {
        let steps = today?.steps ?? 0
        let goal = settings.stepGoal
        let met = steps >= goal
        return HStack(spacing: 10) {
            Text("/ \(goal.formatted())")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(met ? Color.accentColor : .secondary.opacity(0.4))
        }
    }

    private var weightTrailing: some View {
        let delta = weeklyWeightDelta
        let arrow = delta < 0 ? "↓" : (delta > 0 ? "↑" : "·")
        let sign = delta == 0 ? "" : String(format: "%.1f", abs(delta))
        return HStack(spacing: 6) {
            Text("\(arrow) \(sign)")
                .font(Theme.secondaryFont)
                .foregroundStyle(delta < 0 ? Color.accentColor : .secondary)
            Text("\(settings.smoothingDays)d")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary.opacity(0.6))
        }
    }

    private var caloriesTrailing: some View {
        let gap = calorieGapToday
        let absGap = abs(gap)
        let signed = gap >= 0 ? "+\(energyDisplay(absGap))" : "−\(energyDisplay(absGap))"
        return HStack(spacing: 10) {
            Text("/ \(energyDisplay(calorieTarget))")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
            Text(signed)
                .font(Theme.secondaryFont.weight(.medium))
                .foregroundStyle(gap <= 0 ? Color.accentColor : .secondary)
        }
    }

    @ViewBuilder
    private func todayRow(label: String, value: String, trailing: AnyView, action: (() -> Void)?) -> some View {
        let content = HStack {
            Text(label)
                .font(Theme.labelFont)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(Theme.valueFont)
                .foregroundStyle(.primary)
            trailing
        }
        .padding(.horizontal, 18)
        .frame(height: 72)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }
                .buttonStyle(.plain)
        } else {
            content
        }
    }

    // MARK: - Weight trend

    private var weightTrend: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Weight trend")
                    .sectionLabel()
                Spacer()
                Text(weightRangeLabel)
                    .sectionLabel()
            }
            Sparkline(values: trend.smoothedWeights, lineWidth: 1.4, fill: true)
                .frame(height: 70)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var weightRangeLabel: String {
        let smoothed = trend.smoothedWeights.compactMap { $0 }
        guard let lo = smoothed.min(), let hi = smoothed.max() else { return "" }
        return "\(format(lo)) – \(format(hi)) \(settings.weightUnit.label)"
    }

    private var dailyGaps: [Int] {
        snapshots.map { ($0.caloriesEaten ?? 0) - calorieTarget }
    }

    // MARK: - Maintenance hero

    private var maintenanceHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Maintenance")
                    .sectionLabel()
                Spacer()
                deltaPill
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 8)

            ZStack(alignment: .bottomLeading) {
                Sparkline(values: trend.tdeeSeries, lineWidth: 1.0, fill: true)
                    .frame(height: 130)
                    .opacity(0.35)
                    .padding(.horizontal, Theme.gutter)

                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    Text(energyDisplay(trend.estimatedTDEE))
                        .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
                    Text(settings.energyUnit.label)
                        .font(.system(size: 17, weight: .regular).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .padding(.leading, Theme.gutter)
                .padding(.bottom, 8)
            }

            Text("Computed from your \(settings.smoothingDays)-day weight trend × eaten calories.")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 14)
                .padding(.bottom, 28)
        }
    }

    private var deltaPill: some View {
        let d = trend.tdeeDeltaFromLastWeek
        let arrow = d < 0 ? "▼" : (d > 0 ? "▲" : "·")
        return HStack(spacing: 6) {
            Text(arrow)
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
            Text("\(abs(d)) wk-over-wk")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Projected row

    private var projectedRow: some View {
        VStack(spacing: 0) {
            Hairline().padding(.leading, Theme.gutter)
            HStack {
                Text("Projected 4-wk")
                    .font(Theme.labelFont)
                    .foregroundStyle(.secondary)
                Spacer()
                let p = trend.projected4WeekChangeLb
                let sign = p < 0 ? "−" : "+"
                Text("\(sign)\(String(format: "%.1f", abs(p))) lb")
                    .font(.system(size: 19, weight: .regular, design: .serif).monospacedDigit())
                    .foregroundStyle(p < 0 ? Color.accentColor : .primary)
                Text("@ pace")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(.secondary.opacity(0.6))
            }
            .padding(.horizontal, Theme.gutter)
            .frame(height: Theme.rowHeight)
        }
    }

    private func weightString(_ lb: Double?) -> String {
        guard let lb else { return "—" }
        return "\(format(lb)) \(settings.weightUnit.label)"
    }

    private func format(_ lb: Double) -> String {
        switch settings.weightUnit {
        case .lb: return String(format: "%.1f", lb)
        case .kg: return String(format: "%.1f", lb * 0.453592)
        }
    }

    private func caloriesString(_ kcal: Int?) -> String {
        guard let kcal else { return "—" }
        return energyDisplay(kcal)
    }

    private func energyDisplay(_ kcal: Int) -> String {
        switch settings.energyUnit {
        case .kcal: return "\(kcal.formatted())"
        case .kJ:   return "\(Int(Double(kcal) * 4.184).formatted())"
        }
    }

    private func logWeight(_ lb: Double) {
        if settings.demoMode {
            guard let last = demoSnapshots.last else { return }
            demoSnapshots[demoSnapshots.count - 1] = DailySnapshot(
                date: last.date, steps: last.steps, weightLb: lb,
                caloriesEaten: last.caloriesEaten, activeEnergyKcal: last.activeEnergyKcal
            )
        } else {
            Task { await health.saveWeight(lb: lb) }
        }
    }

    private func logCalories(_ kcal: Int) {
        if settings.demoMode {
            guard let last = demoSnapshots.last else { return }
            demoSnapshots[demoSnapshots.count - 1] = DailySnapshot(
                date: last.date, steps: last.steps, weightLb: last.weightLb,
                caloriesEaten: kcal, activeEnergyKcal: last.activeEnergyKcal
            )
        } else {
            Task { await health.saveCalories(kcal: kcal) }
        }
    }
}

#Preview {
    DashboardView().environmentObject(AppSettings())
}
