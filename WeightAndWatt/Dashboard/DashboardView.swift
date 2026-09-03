import SwiftUI

enum Timeframe: Int, CaseIterable, Identifiable {
    case d7 = 7, d30 = 30, d90 = 90
    var id: Int { rawValue }
    var label: String { "\(rawValue)d" }
}

struct DashboardView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @Environment(\.scenePhase) private var scenePhase

    @State private var demoSnapshots: [DailySnapshot] = DemoStore.shared.load() ?? MockData.ninetyDays()
    @State private var showingSettings = false
    @State private var showingWeighIn = false
    @State private var showingCalories = false
    @State private var showingHistory = false
    @State private var detailDay: DailySnapshot?
    @State private var undoAction: UndoAction?
    @State private var timeframe: Timeframe = .d30
    @State private var nowTick = Date()

    private var allSnapshots: [DailySnapshot] {
        settings.demoMode ? demoSnapshots : health.snapshots
    }

    private var snapshots: [DailySnapshot] {
        Array(allSnapshots.suffix(timeframe.rawValue))
    }

    private var today: DailySnapshot? { snapshots.last }
    private var trend: TrendComputation {
        Trend.compute(snapshots, window: settings.smoothingDays)
    }

    private var calorieTarget: Int {
        guard let tdee = trend.estimatedTDEE else { return 0 }
        return tdee - settings.dailyDeficitTarget
    }
    private var calorieGapToday: Int { (today?.caloriesEaten ?? 0) - calorieTarget }
    private var showEmptyState: Bool {
        !settings.demoMode && (snapshots.isEmpty || !health.hasAnyData)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(spacing: 0) {
                    header
                    if showEmptyState {
                        emptyState
                    } else {
                        timeframePicker
                        calGapHero
                        todayCard
                        weightTrend
                        maintenanceHero
                        projectedRow
                    }
                    Spacer(minLength: 60)
                }
            }
            if let err = health.lastError, !showEmptyState {
                ErrorBanner(message: "Health: \(err)",
                            onRetry: { Task { await health.refresh(cutoffHour: settings.dayCutoffHour) } },
                            onDismiss: { health.lastError = nil })
            } else if let undo = undoAction {
                UndoBanner(action: undo, onDismiss: { undoAction = nil })
            }
        }
        .background(Color(.systemBackground))
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(health)
        }
        .sheet(isPresented: $showingHistory) {
            HistoryView(snapshots: allSnapshots, calorieTarget: calorieTarget) { day in
                showingHistory = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    detailDay = day
                }
            }
            .environmentObject(settings)
        }
        .sheet(item: $detailDay) { day in
            DayDetailSheet(
                day: day,
                isToday: Calendar.current.dayBucket(for: Date(), cutoffHour: settings.dayCutoffHour) == day.date,
                onSaveWeight: { lb, date in saveWeightAt(lb, date: date, original: day) },
                onSaveCalories: { kcal, date in saveCaloriesAt(kcal, date: date, original: day) },
                onDeleteWeight: { date in deleteWeightAt(date, original: day) },
                onDeleteCalories: { date in deleteCaloriesAt(date, original: day) },
                onSaveProtein: { g, date in saveProteinAt(g, date: date, original: day) },
                onDeleteProtein: { date in deleteProteinAt(date, original: day) }
            )
            .environmentObject(settings)
        }
        .sheet(isPresented: $showingWeighIn) {
            WeighInSheet { newWeight in logWeight(newWeight) }
                .presentationDetents([.height(280)])
        }
        .sheet(isPresented: $showingCalories) {
            CaloriesSheet(
                current: today?.caloriesEaten ?? 0,
                yesterdayCalories: yesterdayCalories,
                avgLast7: avgLast7Calories
            ) { newCals in logCalories(newCals) }
                .presentationDetents([.height(340)])
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                nowTick = Date()
                if !settings.demoMode { Task { await health.refresh(cutoffHour: settings.dayCutoffHour) } }
                pushWidget()
            }
        }
        .onChange(of: settings.dayCutoffHour) { _, _ in
            if !settings.demoMode { Task { await health.refresh(cutoffHour: settings.dayCutoffHour) } }
            pushWidget()
        }
        .onAppear { pushWidget() }
        .onChange(of: allSnapshots.count) { _, _ in pushWidget() }
        .onChange(of: settings.stepGoal) { _, _ in pushWidget() }
        .onChange(of: settings.dailyDeficitTarget) { _, _ in pushWidget() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            nowTick = Date()
        }
        .onReceive(NotificationCenter.default.publisher(for: .weightAndWattOpenWeighIn)) { _ in
            showingWeighIn = true
        }
        #if DEBUG
        .task { presentDebugSheetIfRequested() }
        #endif
    }

    #if DEBUG
    /// Fleet-loop capture only: opens the sheet named by `-wwShowSheet` so a capture
    /// script can reach every main sheet without tapping through the app.
    private func presentDebugSheetIfRequested() {
        switch DebugLaunch.sheetToShow {
        case "settings": showingSettings = true
        case "history": showingHistory = true
        case "weighin": showingWeighIn = true
        case "calories": showingCalories = true
        case "daydetail":
            detailDay = today ?? DailySnapshot(date: Calendar.current.dayBucket(for: Date(), cutoffHour: settings.dayCutoffHour))
        default: break
        }
    }
    #endif

    private func pushWidget() {
        WidgetSync.push(
            snapshots: allSnapshots,
            stepGoal: settings.stepGoal,
            deficitTarget: settings.dailyDeficitTarget,
            smoothing: settings.smoothingDays,
            cutoffHour: settings.dayCutoffHour
        )
    }

    // Health can be authorized with zero samples yet — that is not the same screen as
    // "not connected." Saying "Connect Apple Health" next to a "Refresh" button once
    // access is already granted told a connected user to do something they'd already done.
    private var emptyStateHeading: String {
        health.auth == .authorized ? "No entries yet" : "Connect Apple Health"
    }

    private var emptyStateBody: String {
        health.auth == .authorized
            ? "Health is connected. Log a weigh-in or a meal below, or wait for today's steps to sync."
            : "Weight & Watt reads your steps, weight, and dietary energy from Health to compute your real maintenance number."
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Text(emptyStateHeading)
                .font(.system(.title2, design: .serif).weight(.light))
            Text(emptyStateBody)
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                Haptics.tap()
                if health.auth == .denied {
                    health.openIOSSettings()
                } else {
                    Task { await health.requestAuthorization() }
                }
            } label: {
                Text(authButtonLabel)
                    .font(.system(size: 15, weight: .medium))
                    .padding(.horizontal, 24).padding(.vertical, 12)
                    .background(Color.accentColor.opacity(0.15), in: Capsule())
                    .foregroundStyle(Color.accentColor)
            }
            .padding(.top, 4)
            if health.auth == .authorized {
                // Connected but nothing logged yet had no way to log anything from this
                // screen — the entry sheets already exist, they just weren't reachable here.
                HStack(spacing: 12) {
                    Button("Log weigh-in") { Haptics.tap(); showingWeighIn = true }
                    Button("Log calories") { Haptics.tap(); showingCalories = true }
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.primary)
                .padding(.top, 8)
            }
            if let err = health.lastError {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(.red.opacity(0.7))
                    .padding(.horizontal, 32)
            }
            Button("Use demo data") {
                Haptics.soft()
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
            Text(nowTick, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                .font(Theme.titleFont)
            if settings.paused {
                Text("PAUSED")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(Capsule().fill(Color.orange.opacity(0.2)))
                    .foregroundStyle(.orange)
            }
            Spacer()
            Button {
                Haptics.tap()
                showingHistory = true
            } label: {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("History")
            Button {
                Haptics.tap()
                showingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 19, weight: .regular))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 12)
        .padding(.bottom, 16)
    }

    private var timeframePicker: some View {
        HStack(spacing: 8) {
            ForEach(Timeframe.allCases) { tf in
                Button {
                    Haptics.soft()
                    withAnimation(.snappy) { timeframe = tf }
                } label: {
                    Text(tf.label)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(timeframe == tf ? Color.primary.opacity(0.08) : .clear)
                        )
                        .foregroundStyle(timeframe == tf ? .primary : .secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 14)
    }

    // MARK: - Cal gap hero

    private var calGapHero: some View {
        let gap = calorieGapToday
        let absGap = abs(gap)
        let signed = gap >= 0 ? "+\(energyDisplay(absGap))" : "−\(energyDisplay(absGap))"
        let inDeficit = gap <= 0
        let canShow = trend.estimatedTDEE != nil
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("Cal gap")
                    .sectionLabel()
                Spacer()
                Text("eaten − target")
                    .sectionLabel()
            }
            if canShow {
                HStack(alignment: .lastTextBaseline, spacing: 8) {
                    Text(signed)
                        .font(.system(size: 56, weight: .light, design: .serif).monospacedDigit())
                        .foregroundStyle(inDeficit ? Color.accentColor : .primary)
                        .accessibilityLabel("\(absGap) \(settings.energyUnit.label) \(inDeficit ? "under" : "over") target")
                    Text(inDeficit ? "under" : "over")
                        .font(Theme.secondaryFont)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(energyDisplay(today?.caloriesEaten ?? 0)) / \(energyDisplay(calorieTarget))")
                        .font(Theme.secondaryFont)
                        .foregroundStyle(.secondary)
                }
            } else {
                calibratingHero
            }
            CalGapBars(gaps: dailyGaps, todayIndex: snapshots.count - 1) { idx in
                guard idx < snapshots.count else { return }
                detailDay = snapshots[idx]
            }
                .frame(height: 96)
                .padding(.top, 4)
            HStack {
                Text("\(timeframe.rawValue) d")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.6))
                Spacer()
                Text("today")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(.secondary.opacity(0.9))
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var calibratingHero: some View {
        let needed = 8
        let have = needed - trend.calibrationDaysRemaining
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("—")
                    .font(.system(size: 56, weight: .light, design: .serif).monospacedDigit())
                    .foregroundStyle(.secondary)
                Text("calibrating")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(max(0, have)) of \(needed)")
                    .font(.system(size: 13, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            calibrationDots(have: max(0, have), total: needed)
        }
    }

    private func calibrationDots(have: Int, total: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < have ? Color.accentColor : Color.primary.opacity(0.12))
                    .frame(width: 8, height: 8)
            }
            Spacer()
        }
    }

    // MARK: - Today card

    private var todayCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                todayRow(label: "Steps",
                         value: today?.steps.map { "\($0.formatted())" } ?? "—",
                         trailing: AnyView(stepsTrailing),
                         action: nil)
                cardDivider
                todayRow(label: "Weigh-in",
                         value: weightString(today?.weightLb),
                         trailing: AnyView(weightTrailing),
                         action: { Haptics.tap(); showingWeighIn = true })
                cardDivider
                todayRow(label: "Calories",
                         value: caloriesString(today?.caloriesEaten),
                         trailing: AnyView(caloriesTrailing),
                         action: { Haptics.tap(); showingCalories = true })
                if settings.showMacros {
                    cardDivider
                    todayRow(label: "Protein",
                             value: today?.proteinG.map { "\(Int($0)) g" } ?? "—",
                             trailing: AnyView(proteinTrailing),
                             action: { Haptics.tap(); detailDay = today })
                    if today?.fatG != nil || today?.carbG != nil {
                        cardDivider
                        macroSecondaryRow
                    }
                }
                if let active = today?.activeEnergyKcal, !settings.showMacros {
                    cardDivider
                    todayRow(label: "Active",
                             value: "\(energyDisplay(active)) \(settings.energyUnit.label)",
                             trailing: AnyView(EmptyView()),
                             action: nil)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: settings.cardShape.radius, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            if let note = proteinShortfallNote {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(.orange.opacity(0.85))
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var proteinShortfallNote: String? {
        guard !settings.paused else { return nil }
        guard settings.showMacros,
              let target = proteinTargetG, target > 0,
              let actual = today?.proteinG else { return nil }
        let short = target - Int(actual)
        guard short >= 20 else { return nil }
        let inDeficit = (today?.caloriesEaten ?? 0) <= calorieTarget
        guard inDeficit else { return nil }
        return "Under protein target by \(short) g while in deficit. Risk of lean-mass loss."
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
                .accessibilityLabel(met ? "Goal met" : "Goal not yet met")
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

    private var weeklyWeightDelta: Double {
        let smoothed = trend.smoothedWeights.compactMap { $0 }
        guard smoothed.count >= 8 else { return 0 }
        return smoothed.last! - smoothed[smoothed.count - 8]
    }

    private var macroSecondaryRow: some View {
        HStack(spacing: 0) {
            macroBlock(label: "Fat", grams: today?.fatG, kcalPerG: 9)
            divLine
            macroBlock(label: "Carb", grams: today?.carbG, kcalPerG: 4)
            divLine
            macroBlock(label: "Active", value: today?.activeEnergyKcal.map { "\(energyDisplay($0))" })
        }
        .frame(height: 56)
    }

    private var divLine: some View {
        Rectangle().fill(Color.primary.opacity(0.06)).frame(width: 0.5, height: 24)
    }

    private func macroBlock(label: String, grams: Double?, kcalPerG: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(grams.map { "\(Int($0)) g" } ?? "—")
                .font(.system(size: 15, weight: .regular).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private func macroBlock(label: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value ?? "—")
                .font(.system(size: 15, weight: .regular).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private var proteinTargetG: Int? {
        guard let lb = today?.weightLb else { return nil }
        let kg = lb * 0.453592
        return Int((kg * settings.proteinPerKg).rounded())
    }

    private var proteinTrailing: some View {
        let actual = today?.proteinG ?? 0
        let target = proteinTargetG ?? 0
        let met = actual >= Double(target) && target > 0
        let short = target > 0 ? max(0, target - Int(actual)) : 0
        return HStack(spacing: 10) {
            Text(target > 0 ? "/ \(target) g" : "/ —")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
            if target > 0 && !met {
                Text("−\(short)")
                    .font(Theme.secondaryFont.weight(.medium))
                    .foregroundStyle(.orange.opacity(0.85))
            } else if met {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Color.accentColor)
            }
        }
    }

    private var caloriesTrailing: some View {
        let gap = calorieGapToday
        let absGap = abs(gap)
        let signed = gap >= 0 ? "+\(energyDisplay(absGap))" : "−\(energyDisplay(absGap))"
        let canShow = trend.estimatedTDEE != nil
        return HStack(spacing: 10) {
            Text(canShow ? "/ \(energyDisplay(calorieTarget))" : "/ —")
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
            if canShow {
                Text(signed)
                    .font(Theme.secondaryFont.weight(.medium))
                    .foregroundStyle(gap <= 0 ? Color.accentColor : .secondary)
            }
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
        .frame(height: settings.density.rowHeight)
        .contentShape(Rectangle())

        if let action {
            Button(action: action) { content }
                .buttonStyle(PressableRowStyle())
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
            ZStack(alignment: .topLeading) {
                Sparkline(values: trend.smoothedWeights, lineWidth: 1.4, fill: true)
                    .frame(height: 70)
                if let hi = smoothedHi, let lo = smoothedLo, hi != lo {
                    VStack(alignment: .leading) {
                        Text(format(hi))
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(.secondary.opacity(0.6))
                        Spacer()
                        Text(format(lo))
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(.secondary.opacity(0.6))
                    }
                    .frame(height: 70)
                }
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var smoothedHi: Double? { trend.smoothedWeights.compactMap { $0 }.max() }
    private var smoothedLo: Double? { trend.smoothedWeights.compactMap { $0 }.min() }

    private var weightRangeLabel: String {
        guard let lo = smoothedLo, let hi = smoothedHi else { return "" }
        return "\(format(lo)) – \(format(hi)) \(settings.weightUnit.label)"
    }

    private var dailyGaps: [Int] {
        guard trend.estimatedTDEE != nil else { return Array(repeating: 0, count: snapshots.count) }
        return snapshots.map { ($0.caloriesEaten ?? 0) - calorieTarget }
    }

    // MARK: - Maintenance hero

    private var maintenanceHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Maintenance")
                    .sectionLabel()
                Spacer()
                if trend.estimatedTDEE != nil { deltaPill }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 8)

            ZStack(alignment: .bottomLeading) {
                Sparkline(values: trend.tdeeSeries, lineWidth: 1.0, fill: true)
                    .frame(height: 130)
                    .opacity(0.35)
                    .padding(.horizontal, Theme.gutter)

                HStack(alignment: .lastTextBaseline, spacing: 10) {
                    if let tdee = trend.estimatedTDEE {
                        Text(energyDisplay(tdee))
                            .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
                        Text(settings.energyUnit.label)
                            .font(.system(size: 17, weight: .regular).monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text("—")
                            .font(.system(size: 64, weight: .light, design: .serif).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Text(settings.energyUnit.label)
                            .font(.system(size: 17, weight: .regular).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.leading, Theme.gutter)
                .padding(.bottom, 8)
            }

            Text(maintenanceFooter)
                .font(Theme.secondaryFont)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 14)
                .padding(.bottom, 28)
        }
    }

    private var maintenanceFooter: String {
        if trend.isCalibrating {
            return "Need \(trend.calibrationDaysRemaining) more weigh-ins to estimate your maintenance number."
        }
        return "Eaten calories adjusted by your \(settings.smoothingDays)-day weight trend."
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
                Text(trend.estimatedTDEE != nil ? "\(sign)\(String(format: "%.1f", abs(p))) lb" : "—")
                    .font(.system(size: 19, weight: .regular, design: .serif).monospacedDigit())
                    .foregroundStyle(p < 0 && trend.estimatedTDEE != nil ? Color.accentColor : .primary)
                Text("@ pace")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(.secondary.opacity(0.6))
            }
            .padding(.horizontal, Theme.gutter)
            .frame(height: Theme.rowHeight)
        }
    }

    // MARK: - Helpers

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

    private var yesterdayCalories: Int? {
        guard allSnapshots.count >= 2 else { return nil }
        return allSnapshots[allSnapshots.count - 2].caloriesEaten
    }

    private var avgLast7Calories: Int? {
        let recent = allSnapshots.suffix(7).compactMap { $0.caloriesEaten }
        guard !recent.isEmpty else { return nil }
        return recent.reduce(0, +) / recent.count
    }

    private func logWeight(_ lb: Double) {
        guard let last = allSnapshots.last else { return }
        let original = last.weightLb
        saveWeightAt(lb, date: last.date, original: last)
        showUndo("Weigh-in saved", original: original) { lb in
            Task { @MainActor in
                if let lb { _ = lb; await applyWeightUndo(lb, date: last.date) }
                else { await deleteWeightDirect(last.date) }
            }
        }
    }

    private func logCalories(_ kcal: Int) {
        guard let last = allSnapshots.last else { return }
        let original = last.caloriesEaten
        saveCaloriesAt(kcal, date: last.date, original: last)
        showUndoInt("Calories saved", original: original) { kcal in
            Task { @MainActor in
                if let kcal { await applyCaloriesUndo(kcal, date: last.date) }
                else { await deleteCaloriesDirect(last.date) }
            }
        }
    }

    private func saveWeightAt(_ lb: Double, date: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: lb,
                              caloriesEaten: snap.caloriesEaten, activeEnergyKcal: snap.activeEnergyKcal)
            }
        } else {
            Task { await health.saveWeight(lb: lb, date: date) }
        }
    }

    private func saveCaloriesAt(_ kcal: Int, date: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: snap.weightLb,
                              caloriesEaten: kcal, activeEnergyKcal: snap.activeEnergyKcal)
            }
        } else {
            Task { await health.saveCalories(kcal: kcal, date: date) }
        }
    }

    private func deleteWeightAt(_ date: Date, original: DailySnapshot) {
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: nil,
                              caloriesEaten: snap.caloriesEaten, activeEnergyKcal: snap.activeEnergyKcal)
            }
        } else {
            Task { await health.deleteWeight(on: date) }
        }
    }

    private func saveProteinAt(_ g: Double, date: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: snap.weightLb,
                              caloriesEaten: snap.caloriesEaten, activeEnergyKcal: snap.activeEnergyKcal,
                              proteinG: g, fatG: snap.fatG, carbG: snap.carbG)
            }
        } else {
            Task { await health.saveProtein(g: g, date: date) }
        }
    }

    private func deleteProteinAt(_ date: Date, original: DailySnapshot) {
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: snap.weightLb,
                              caloriesEaten: snap.caloriesEaten, activeEnergyKcal: snap.activeEnergyKcal,
                              proteinG: nil, fatG: snap.fatG, carbG: snap.carbG)
            }
        } else {
            Task { await health.deleteProtein(on: date) }
        }
    }

    private func deleteCaloriesAt(_ date: Date, original: DailySnapshot) {
        if settings.demoMode {
            updateDemo(date: date) { snap in
                DailySnapshot(date: snap.date, steps: snap.steps, weightLb: snap.weightLb,
                              caloriesEaten: nil, activeEnergyKcal: snap.activeEnergyKcal)
            }
        } else {
            Task { await health.deleteCalories(on: date) }
        }
    }

    private func updateDemo(date: Date, mutate: (DailySnapshot) -> DailySnapshot) {
        let cal = Calendar.current
        guard let i = demoSnapshots.firstIndex(where: { cal.isDate($0.date, inSameDayAs: date) }) else { return }
        demoSnapshots[i] = mutate(demoSnapshots[i])
        DemoStore.shared.save(demoSnapshots)
    }

    private func applyWeightUndo(_ lb: Double, date: Date) async {
        if settings.demoMode {
            updateDemo(date: date) { DailySnapshot(date: $0.date, steps: $0.steps, weightLb: lb,
                                                   caloriesEaten: $0.caloriesEaten, activeEnergyKcal: $0.activeEnergyKcal) }
        } else {
            await health.deleteWeight(on: date)
            await health.saveWeight(lb: lb, date: date)
        }
    }

    private func deleteWeightDirect(_ date: Date) async {
        if settings.demoMode {
            updateDemo(date: date) { DailySnapshot(date: $0.date, steps: $0.steps, weightLb: nil,
                                                   caloriesEaten: $0.caloriesEaten, activeEnergyKcal: $0.activeEnergyKcal) }
        } else {
            await health.deleteWeight(on: date)
        }
    }

    private func applyCaloriesUndo(_ kcal: Int, date: Date) async {
        if settings.demoMode {
            updateDemo(date: date) { DailySnapshot(date: $0.date, steps: $0.steps, weightLb: $0.weightLb,
                                                   caloriesEaten: kcal, activeEnergyKcal: $0.activeEnergyKcal) }
        } else {
            await health.deleteCalories(on: date)
            await health.saveCalories(kcal: kcal, date: date)
        }
    }

    private func deleteCaloriesDirect(_ date: Date) async {
        if settings.demoMode {
            updateDemo(date: date) { DailySnapshot(date: $0.date, steps: $0.steps, weightLb: $0.weightLb,
                                                   caloriesEaten: nil, activeEnergyKcal: $0.activeEnergyKcal) }
        } else {
            await health.deleteCalories(on: date)
        }
    }

    private func showUndo(_ label: String, original: Double?, apply: @escaping (Double?) -> Void) {
        undoAction = UndoAction(label: label) { apply(original) }
    }
    private func showUndoInt(_ label: String, original: Int?, apply: @escaping (Int?) -> Void) {
        undoAction = UndoAction(label: label) { apply(original) }
    }
}

struct PressableRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.06 : 0)
            )
    }
}

#Preview {
    DashboardView()
        .environmentObject(AppSettings())
        .environmentObject(HealthStore())
}
