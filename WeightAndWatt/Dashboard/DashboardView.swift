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
        // The math always sees the full history. The timeframe picker only changes how much
        // of the result is drawn, so the maintenance number is the same on 7d, 30d and 90d.
        Trend.compute(allSnapshots, window: settings.smoothingDays)
    }
    private var visibleTrendWeights: [Double?] {
        Array(trend.smoothedWeights.suffix(timeframe.rawValue))
    }

    private var calorieTarget: Int {
        guard let tdee = trend.estimatedTDEE else { return 0 }
        return CalorieTarget.daily(maintenance: tdee, deficit: settings.dailyDeficitTarget)
    }
    private var calorieGapToday: Int { (today?.caloriesEaten ?? 0) - calorieTarget }
    private var showEmptyState: Bool {
        !settings.demoMode && (snapshots.isEmpty || !health.hasAnyData)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        header
                        if settings.demoMode { sampleDataNote }
                        if showEmptyState {
                            emptyState
                        } else {
                            timeframePicker
                            calGapHero
                            todayCard
                            weightTrend
                            maintenanceHero
                                .id("maintenanceHero")
                            projectedRow
                        }
                        Spacer(minLength: 60)
                    }
                }
                #if DEBUG
                .task {
                    // scrollTo with the RAW Optional<String> (rather than the unwrapped
                    // String) never matched the "maintenanceHero" id — SwiftUI took that
                    // as "scroll to a view that doesn't exist" and blanked the ScrollView
                    // instead of no-op'ing.
                    if let target = DebugLaunch.scrollTarget {
                        try? await Task.sleep(for: .milliseconds(400))
                        proxy.scrollTo(target, anchor: .top)
                    }
                }
                #endif
            }
            if let err = health.lastError, !showEmptyState {
                ErrorBanner(message: "Health: \(err)",
                            onRetry: { Task { await health.refresh() } },
                            onDismiss: { health.lastError = nil })
            } else if let undo = undoAction {
                // Each entry gets its own five seconds. An older banner's timer can't close a newer one.
                UndoBanner(action: undo, onDismiss: { if undoAction?.id == undo.id { undoAction = nil } })
                    .id(undo.id)
            }
        }
        .background(SunWash())
        .foregroundStyle(Palette.ink)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(health)
        }
        .sheet(isPresented: $showingHistory) {
            HistoryView(snapshots: allSnapshots,
                        calorieTarget: trend.estimatedTDEE == nil ? nil : calorieTarget) { day in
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
                checkWeight: { weighInQuestion($0, on: day.date) },
                onSaveProtein: { g, date in saveProteinAt(g, date: date, original: day) },
                onDeleteProtein: { date in deleteProteinAt(date, original: day) }
            )
            .environmentObject(settings)
        }
        .sheet(isPresented: $showingWeighIn) {
            WeighInSheet(unit: settings.weightUnit, check: { weighInQuestion($0, on: allSnapshots.last?.date ?? Date()) }) { newWeight in logWeight(newWeight) }
                .presentationDetents([.height(280)])
        }
        .sheet(isPresented: $showingCalories) {
            CaloriesSheet(
                current: today?.caloriesEaten ?? 0,
                yesterdayCalories: yesterdayCalories,
                avgLast7: avgLast7Calories,
                unit: settings.energyUnit
            ) { newCals in logCalories(newCals) }
                .presentationDetents([.height(340)])
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                nowTick = Date()
                if !settings.demoMode { Task { await health.refresh() } }
                pushWidget()
            }
        }
        .onChange(of: settings.dayCutoffHour) { _, _ in
            if !settings.demoMode { Task { await health.refresh() } }
            pushWidget()
        }
        .onAppear { pushWidget() }
        .onChange(of: allSnapshots) { _, _ in pushWidget() }
        .onChange(of: health.lastError) { _, error in
            if error != nil, !health.lastEditTook { undoAction = nil }
        }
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
    /// For screenshots: opens the sheet named by `-wwShowSheet` so a capture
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
        if health.auth == .authorized { return health.savingRefused ? "Nothing from Health" : "No entries yet" }
        return "Connect Apple Health"
    }

    private var emptyStateBody: String {
        if health.auth == .authorized && health.savingRefused {
            return "Weight & Watt can't save to Health and isn't seeing any data there. To change that, open the Health app, tap your picture, then Apps, then Weight & Watt."
        }
        return health.auth == .authorized
            ? "Log a weigh-in or a meal below, or wait for today's steps to sync."
            : "Weight & Watt reads your steps, weight, and dietary energy from Health to compute your real maintenance number."
    }

    /// Every number on the screen is made up in demo mode, so the screen has to say so.
    private var sampleDataNote: some View {
        HStack(spacing: 6) {
            Text("Sample data, not yours.")
                .foregroundStyle(Palette.inkSecondary)
            Button("Use Apple Health") {
                Haptics.tap()
                settings.demoMode = false
                Task { await health.requestAuthorization() }
            }
            .fontWeight(.semibold)
            .foregroundStyle(Palette.ink)
            Spacer()
        }
        .font(.system(size: 13))
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Text(emptyStateHeading)
                .font(.system(.title2, design: .serif).weight(.light))
            Text(emptyStateBody)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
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
                    .background(Palette.greenField, in: Capsule())
                    .foregroundStyle(Palette.green)
            }
            .padding(.top, 4)
            if health.auth == .authorized && !health.savingRefused {
                // Connected but nothing logged yet had no way to log anything from this
                // screen — the entry sheets already exist, they just weren't reachable here.
                HStack(spacing: 12) {
                    Button("Log weigh-in") { Haptics.tap(); showingWeighIn = true }
                    Button("Log calories") { Haptics.tap(); showingCalories = true }
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Palette.ink)
                .padding(.top, 8)
            }
            if let err = health.lastError {
                Text(err)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.rust.opacity(0.7))
                    .padding(.horizontal, 32)
            }
            Button("Use demo data") {
                Haptics.soft()
                settings.demoMode = true
            }
            .font(Theme.secondaryFont)
            .foregroundStyle(Palette.inkSecondary)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private var authButtonLabel: String {
        switch health.auth {
        case .unknown: return "Connect Health"
        case .requesting: return "Requesting…"
        case .authorized: return health.isLoading ? "Loading…" : health.savingRefused ? "Check again" : "Refresh"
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
                    .background(Capsule().fill(Palette.rust.opacity(0.2)))
                    .foregroundStyle(Palette.rust)
            }
            Spacer()
            Button {
                Haptics.tap()
                showingHistory = true
            } label: {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(Palette.inkSecondary)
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
                    .foregroundStyle(Palette.inkSecondary)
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
                                .fill(timeframe == tf ? Palette.ink.opacity(0.08) : .clear)
                        )
                        .foregroundStyle(timeframe == tf ? .primary : Palette.inkSecondary)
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
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(inDeficit ? Color.accentColor : Palette.ink)
                        .accessibilityLabel("\(energyDisplay(absGap)) \(settings.energyUnit.label) \(inDeficit ? "under" : "over") target")
                    Text(inDeficit ? "under" : "over")
                        .font(Theme.secondaryFont)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(Palette.inkSecondary)
                    Spacer()
                    Text("\(energyDisplay(today?.caloriesEaten ?? 0)) / \(energyDisplay(calorieTarget))")
                        .font(Theme.secondaryFont)
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(Palette.inkSecondary)
                }
                if let tdee = trend.estimatedTDEE,
                   CalorieTarget.isHeld(maintenance: tdee, deficit: settings.dailyDeficitTarget) {
                    Text("Target held at \(energyDisplay(CalorieTarget.minimum)) \(settings.energyUnit.label). Going lower is a doctor's call.")
                        .font(Theme.secondaryFont)
                        .foregroundStyle(Palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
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
                    .foregroundStyle(Palette.inkSecondary.opacity(0.6))
                Spacer()
                Text("today")
                    .font(.system(size: 11, weight: .regular).monospacedDigit())
                    .foregroundStyle(Palette.inkSecondary.opacity(0.9))
            }
        }
        .padding(20)
        .padding(.top, 12)
        .background(LedgerBackground(ruleCount: 2))
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var calibratingHero: some View {
        let needed = Trend.requiredWeighIns
        let have = needed - trend.calibrationDaysRemaining
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text("—")
                    .font(.system(size: 56, weight: .light, design: .serif).monospacedDigit())
                    .foregroundStyle(Palette.inkSecondary)
                Text(waitingLabel)
                    .font(Theme.secondaryFont)
                    .foregroundStyle(Palette.inkSecondary)
                Spacer()
                if trend.isCalibrating {
                    Text("\(max(0, have)) of \(needed)")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(Palette.inkSecondary)
                }
            }
            if trend.isCalibrating {
                calibrationDots(have: max(0, have), total: needed)
            }
        }
    }

    private var waitingLabel: String {
        switch trend.status {
        case .needsWeighIns, .ready: return "calibrating"
        case .needsRecentWeighIns: return "needs weigh-ins"
        case .needsNewWeighIn: return "needs a weigh-in"
        case .needsCalories: return "needs calories"
        }
    }

    private func calibrationDots(have: Int, total: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(0..<total, id: \.self) { i in
                Circle()
                    .fill(i < have ? Color.accentColor : Palette.ink.opacity(0.12))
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
            .paperCard(corner: settings.cardShape.radius)
            if let note = proteinShortfallNote {
                Text(note)
                    .font(.system(size: 12))
                    .foregroundStyle(Palette.rust.opacity(0.85))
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
            .fill(Palette.ink.opacity(0.06))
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
                .foregroundStyle(Palette.inkSecondary)
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(met ? Color.accentColor : Palette.inkSecondary.opacity(0.4))
                .accessibilityLabel(met ? "Goal met" : "Goal not yet met")
        }
    }

    private var weightTrailing: some View {
        let delta = settings.weightUnit.fromPounds(trend.weeklyTrendChangeLb ?? 0)
        let arrow = delta < 0 ? "↓" : (delta > 0 ? "↑" : "·")
        let sign = delta == 0 ? "" : String(format: "%.1f", abs(delta))
        return HStack(spacing: 6) {
            Text("\(arrow) \(sign)")
                .font(Theme.secondaryFont)
                .foregroundStyle(delta < 0 ? Color.accentColor : Palette.inkSecondary)
            Text("\(Trend.windowDays)d")
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary.opacity(0.6))
        }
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
        Rectangle().fill(Palette.ink.opacity(0.06)).frame(width: 0.5, height: 24)
    }

    private func macroBlock(label: String, grams: Double?, kcalPerG: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.inkSecondary)
            Text(grams.map { "\(Int($0)) g" } ?? "—")
                .font(.system(size: 15, weight: .regular).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private func macroBlock(label: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(Palette.inkSecondary)
            Text(value ?? "—")
                .font(.system(size: 15, weight: .regular).monospacedDigit())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private var proteinTargetG: Int? {
        // Falls back to the trend weight, so the target does not vanish each morning
        // until the day's weigh-in is logged.
        guard let lb = today?.weightLb ?? trend.smoothedWeights.last ?? nil else { return nil }
        let kg = WeightUnit.kg.fromPounds(lb)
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
                .foregroundStyle(Palette.inkSecondary)
            if target > 0 && !met {
                Text("−\(short)")
                    .font(Theme.secondaryFont.weight(.medium))
                    .foregroundStyle(Palette.rust.opacity(0.85))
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
                .foregroundStyle(Palette.inkSecondary)
            if canShow {
                Text(signed)
                    .font(Theme.secondaryFont.weight(.medium))
                    .foregroundStyle(gap <= 0 ? Color.accentColor : Palette.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private func todayRow(label: String, value: String, trailing: AnyView, action: (() -> Void)?) -> some View {
        let content = HStack {
            Text(label)
                .font(Theme.labelFont)
                .foregroundStyle(Palette.inkSecondary)
            Spacer()
            Text(value)
                .font(Theme.valueFont)
                .foregroundStyle(Palette.ink)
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
                Sparkline(values: visibleTrendWeights, lineWidth: 1.4, fill: true)
                    .frame(height: 70)
                if let hi = smoothedHi, let lo = smoothedLo, hi != lo {
                    VStack(alignment: .leading) {
                        Text(format(hi))
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(Palette.inkSecondary.opacity(0.6))
                        Spacer()
                        Text(format(lo))
                            .font(.system(size: 10, weight: .regular).monospacedDigit())
                            .foregroundStyle(Palette.inkSecondary.opacity(0.6))
                    }
                    .frame(height: 70)
                }
            }
            ScalePlatform()
                .frame(height: 22)
                .padding(.top, 2)
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 36)
    }

    private var smoothedHi: Double? { visibleTrendWeights.compactMap { $0 }.max() }
    private var smoothedLo: Double? { visibleTrendWeights.compactMap { $0 }.min() }

    private var weightRangeLabel: String {
        guard let lo = smoothedLo, let hi = smoothedHi else { return "" }
        return "\(format(lo)) – \(format(hi)) \(settings.weightUnit.label)"
    }

    private var dailyGaps: [Int] {
        guard trend.estimatedTDEE != nil else { return Array(repeating: 0, count: snapshots.count) }
        // A day with nothing logged draws no bar. Counting it as zero eaten would paint it
        // as the largest deficit on the chart.
        return snapshots.map { $0.caloriesEaten.map { $0 - calorieTarget } ?? 0 }
    }

    // MARK: - Maintenance hero

    private var maintenanceHero: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Maintenance")
                    .sectionLabel()
                Spacer()
                if let delta = trend.tdeeDeltaFromLastWeek { deltaPill(delta) }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, 8)

            BrassDialGauge(
                needleFraction: dialNeedleFraction,
                centerValue: trend.estimatedTDEE.map { energyDisplay($0) } ?? "—",
                centerUnit: settings.energyUnit.label,
                isCalibrating: trend.estimatedTDEE == nil
            )
            .frame(height: 260)
            .padding(.horizontal, Theme.gutter)
            .accessibilityElement()
            .accessibilityLabel(dialAccessibilityLabel)

            Text(maintenanceFooter)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 14)
                .padding(.bottom, 28)
        }
    }

    private var maintenanceFooter: String {
        switch trend.status {
        case .needsWeighIns(let n):
            return "Need \(n) more \(n == 1 ? "weigh-in" : "weigh-ins") to estimate your maintenance number."
        case .needsRecentWeighIns:
            return "Not enough recent weigh-ins to estimate your maintenance number. It takes \(Trend.requiredWeighInsInWindow) within eight days, the latest from the past week."
        case .needsNewWeighIn:
            return "Weigh in to get your maintenance number. It only counts food logged before your latest weigh-in."
        case .needsCalories(let n):
            return "Need \(n) more \(n == 1 ? "day" : "days") of logged calories this week to estimate your maintenance number."
        case .ready:
            return "Eaten calories adjusted by your \(settings.smoothingDays)-day weight trend."
        }
    }

    // The dial's needle reads the same "day's balance" as the cal-gap ledger above it —
    // one instrument, the way a real utility meter reads load against a fixed scale.
    // ±600 kcal fully deflects the needle; that is roughly 2.5x the default deficit
    // target, wide enough that an ordinary day doesn't pin the needle at the stop.
    private var dialNeedleFraction: Double {
        guard trend.estimatedTDEE != nil else { return 0 }
        return max(-1, min(1, Double(calorieGapToday) / 600.0))
    }

    private var dialAccessibilityLabel: String {
        guard let tdee = trend.estimatedTDEE else {
            return "Maintenance not available. \(maintenanceFooter)"
        }
        let gap = calorieGapToday
        let state = gap <= 0 ? "under" : "over"
        return "Maintenance \(energyDisplay(tdee)) \(settings.energyUnit.label). Today \(energyDisplay(abs(gap))) \(state) target."
    }

    private func deltaPill(_ d: Int) -> some View {
        let arrow = d < 0 ? "▼" : (d > 0 ? "▲" : "·")
        return HStack(spacing: 6) {
            Text(arrow)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
            Text("\(energyDisplay(abs(d))) wk-over-wk")
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
        }
    }

    // MARK: - Projected row

    private var projectedRow: some View {
        VStack(spacing: 0) {
            Hairline().padding(.leading, Theme.gutter)
            HStack {
                Text("Projected 4-wk")
                    .font(Theme.labelFont)
                    .foregroundStyle(Palette.inkSecondary)
                Spacer()
                let p = trend.estimatedTDEE == nil ? nil : trend.projected4WeekChangeLb
                Text(p.map { "\($0 < 0 ? "−" : "+")\(format(abs($0))) \(settings.weightUnit.label)" } ?? "—")
                    .font(.system(size: 19, weight: .regular, design: .serif).monospacedDigit())
                    .foregroundStyle((p ?? 0) < 0 ? Color.accentColor : Palette.ink)
                Text("@ pace")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(Palette.inkSecondary.opacity(0.6))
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
        String(format: "%.1f", settings.weightUnit.fromPounds(lb))
    }

    private func caloriesString(_ kcal: Int?) -> String {
        guard let kcal else { return "—" }
        return energyDisplay(kcal)
    }

    private func energyDisplay(_ kcal: Int) -> String {
        settings.energyUnit.fromKcal(kcal).formatted()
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

    private func weighInQuestion(_ lb: Double, on day: Date) -> String? {
        WeighInCheck.question(lb, on: day, in: allSnapshots, unit: settings.weightUnit)
    }

    private func logWeight(_ lb: Double) {
        guard let last = allSnapshots.last else { return }
        let original = last.weightLb
        saveWeightAt(lb, date: last.date, original: last)
        showUndo("Weigh-in saved", original: original) { lb in
            Task { @MainActor in
                if let lb { await applyWeightUndo(lb, date: last.date) }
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

    // `day` is the snapshot's bucket date. HealthStore picks the sample timestamp, so an
    // entry reads back into the same day whatever the day-cutoff setting is.

    private func saveWeightAt(_ lb: Double, date day: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: day) { $0.weightLb = lb }
        } else {
            Task { await health.setWeight(lb: lb, on: day) }
        }
    }

    private func saveCaloriesAt(_ kcal: Int, date day: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: day) { $0.caloriesEaten = kcal }
        } else {
            Task { await health.setCalories(kcal: kcal, on: day) }
        }
    }

    private func saveProteinAt(_ g: Double, date day: Date, original: DailySnapshot) {
        Haptics.confirm()
        if settings.demoMode {
            updateDemo(date: day) { $0.proteinG = g }
        } else {
            Task { await health.setProtein(g: g, on: day) }
        }
    }

    private func deleteWeightAt(_ day: Date, original: DailySnapshot) {
        Task { await deleteWeightDirect(day) }
        showUndo("Weigh-in deleted", original: original.weightLb) { lb in
            Task { @MainActor in if let lb { await applyWeightUndo(lb, date: day) } }
        }
    }

    private func deleteCaloriesAt(_ day: Date, original: DailySnapshot) {
        Task { await deleteCaloriesDirect(day) }
        showUndoInt("Calories deleted", original: original.caloriesEaten) { kcal in
            Task { @MainActor in if let kcal { await applyCaloriesUndo(kcal, date: day) } }
        }
    }

    private func deleteProteinAt(_ day: Date, original: DailySnapshot) {
        if settings.demoMode {
            updateDemo(date: day) { $0.proteinG = nil }
        } else {
            Task { await health.deleteProtein(on: day) }
        }
        showUndo("Protein deleted", original: original.proteinG) { g in
            if let g { saveProteinAt(g, date: day, original: original) }
        }
    }

    /// Edits one demo day in place. Mutating a copy keeps the fields the edit does not touch.
    private func updateDemo(date: Date, mutate: (inout DailySnapshot) -> Void) {
        let cal = Calendar.current
        guard let i = demoSnapshots.firstIndex(where: { cal.isDate($0.date, inSameDayAs: date) }) else { return }
        mutate(&demoSnapshots[i])
        DemoStore.shared.save(demoSnapshots)
    }

    private func applyWeightUndo(_ lb: Double, date day: Date) async {
        if settings.demoMode {
            updateDemo(date: day) { $0.weightLb = lb }
        } else {
            await health.setWeight(lb: lb, on: day)
        }
    }

    private func deleteWeightDirect(_ day: Date) async {
        if settings.demoMode {
            updateDemo(date: day) { $0.weightLb = nil }
        } else {
            await health.deleteWeight(on: day)
        }
    }

    private func applyCaloriesUndo(_ kcal: Int, date day: Date) async {
        if settings.demoMode {
            updateDemo(date: day) { $0.caloriesEaten = kcal }
        } else {
            await health.setCalories(kcal: kcal, on: day)
        }
    }

    private func deleteCaloriesDirect(_ day: Date) async {
        if settings.demoMode {
            updateDemo(date: day) { $0.caloriesEaten = nil }
        } else {
            await health.deleteCalories(on: day)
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
                Palette.ink.opacity(configuration.isPressed ? 0.06 : 0)
            )
    }
}

#Preview {
    DashboardView()
        .environmentObject(AppSettings())
        .environmentObject(HealthStore())
}
