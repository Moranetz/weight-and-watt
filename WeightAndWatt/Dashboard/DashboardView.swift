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
                            scaleHero
                            foodCard
                            todayCard
                            weightTrend
                            maintenanceCard
                                .id("maintenanceHero")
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
        .background(BlueField())
        // Keeps the clock on blue when cards scroll under it.
        .overlay(alignment: .top) { Color.clear.frame(height: 0).background(Palette.field, ignoresSafeAreaEdges: .top) }
        .foregroundStyle(Palette.ink)
        .preferredColorScheme(.light)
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
                .presentationDetents([.height(300), .large])
        }
        .sheet(isPresented: $showingCalories) {
            CaloriesSheet(
                current: today?.caloriesEaten ?? 0,
                yesterdayCalories: yesterdayCalories,
                avgLast7: avgLast7Calories,
                unit: settings.energyUnit
            ) { newCals in logCalories(newCals) }
                .presentationDetents([.height(390), .large])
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
        .onChange(of: settings.weightUnit) { _, _ in pushWidget() }
        .onChange(of: settings.energyUnit) { _, _ in pushWidget() }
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
            cutoffHour: settings.dayCutoffHour,
            weightUnit: settings.weightUnit,
            energyUnit: settings.energyUnit,
            onTheScale: reading.latestDate == allSnapshots.last?.date && reading.changeLb != nil ? "\(dialTop(reading)), \(dialBottom(reading))".lowercased() : nil,
            pretzel: reading.verdict == .mostlyWater && (reading.changeLb ?? 0) > 0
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
            : "Weight & Watt reads your steps, weight, and dietary energy from Health to work out what you really burn."
    }

    /// Every number on the screen is made up in demo mode, so the screen has to say so.
    private var sampleDataNote: some View {
        HStack(spacing: 8) {
            Text("Sample data, not yours.")
                .foregroundStyle(Palette.onField)
            Button {
                Haptics.tap()
                settings.demoMode = false
                Task { await health.requestAuthorization() }
            } label: {
                Text("Use Apple Health").underline().frame(minHeight: 44)
            }
            .foregroundStyle(Palette.gold)
            Spacer(minLength: 0)
        }
        .font(Theme.text(15, .semibold))
        .padding(.horizontal, Theme.gutter)
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            BathroomScale(top: "HELLO", bottom: "STEP ON", pretzel: false)
                .frame(maxWidth: 260)
                .accessibilityHidden(true)
            VStack(spacing: 12) {
                Text(emptyStateHeading)
                    .font(Theme.slab(24))
                Text(emptyStateBody)
                    .font(Theme.text(16))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if let err = health.lastError {
                    Text(err)
                        .font(Theme.secondaryFont)
                        .foregroundStyle(Palette.rust)
                }
            }
            .padding(18)
            .frame(maxWidth: .infinity)
            .paperCard(corner: settings.cardShape.radius)
            if health.auth == .authorized && !health.savingRefused {
                Button("Weigh in") { Haptics.tap(); showingWeighIn = true }.buttonStyle(GoldButton())
                HStack(spacing: 24) {
                    linkButton("Log calories") { Haptics.tap(); showingCalories = true }
                    linkButton(authButtonLabel) { Haptics.tap(); Task { await health.requestAuthorization() } }
                }
            } else {
                Button(authButtonLabel) {
                    Haptics.tap()
                    if health.auth == .denied {
                        health.openIOSSettings()
                    } else {
                        Task { await health.requestAuthorization() }
                    }
                }
                .buttonStyle(GoldButton())
                .disabled(health.auth == .requesting || health.auth == .unavailable)
            }
            linkButton("Look around with sample data") {
                Haptics.soft()
                settings.demoMode = true
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 8)
    }

    private func linkButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).underline().font(Theme.text(16, .semibold)).foregroundStyle(Palette.onField).frame(minHeight: 44)
        }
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
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(nowTick, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                    .font(Theme.slab(25))
                    .foregroundStyle(Palette.onField)
                    .fixedSize(horizontal: false, vertical: true)
                if settings.paused {
                    Text("On vacation").font(Theme.text(14, .semibold)).foregroundStyle(Palette.gold)
                }
            }
            Spacer(minLength: 8)
            headerButton("list.bullet.rectangle", "History") { showingHistory = true }
            headerButton("slider.horizontal.3", "Settings") { showingSettings = true }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private func headerButton(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.tap(); action() } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.onField)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }

    private var timeframePicker: some View {
        HStack(spacing: 8) {
            ForEach(Timeframe.allCases) { tf in
                Button {
                    Haptics.soft()
                    withAnimation(.snappy) { timeframe = tf }
                } label: {
                    Text(tf.label)
                        .font(Theme.text(14, .semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(
                            Capsule()
                                .fill(timeframe == tf ? Palette.gold : Palette.paperDeep)
                        )
                        .foregroundStyle(Palette.ink)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tf.rawValue) days")
                .accessibilityAddTraits(timeframe == tf ? .isSelected : [])
            }
            Spacer()
        }
    }

    // MARK: - The scale

    private var reading: ScaleReading { ScaleReading.read(allSnapshots, maintenance: trend.estimatedTDEE) }

    private var scaleHero: some View {
        let r = reading
        return VStack(spacing: 12) {
            Button { Haptics.tap(); showingWeighIn = true } label: {
                BathroomScale(top: dialTop(r), bottom: dialBottom(r), pretzel: r.verdict == .mostlyWater && (r.changeLb ?? 0) > 0)
                    // A new weigh-in drops the pretzel again.
                    .id("\(r.latestLb ?? 0)-\(r.verdict)")
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 330)
            .accessibilityLabel("\(dialTop(r)), \(dialBottom(r)). \(scaleNote(r))")
            .accessibilityHint("Opens the weigh-in")
            Text(scaleNote(r))
                .font(Theme.text(16, .medium))
                .foregroundStyle(Palette.onField)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
            if today?.weightLb == nil {
                Button("Weigh in") { Haptics.tap(); showingWeighIn = true }.buttonStyle(GoldButton())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 20)
    }

    private func signedWeight(_ lb: Double) -> String { "\(lb < 0 ? "−" : "+")\(format(abs(lb)))" }

    private func dialTop(_ r: ScaleReading) -> String {
        guard let lb = r.latestLb else { return "HELLO" }
        guard let change = r.changeLb else { return "\(format(lb)) \(settings.weightUnit.label.uppercased())" }
        return "\(signedWeight(change)) \(settings.weightUnit.label.uppercased())"
    }

    private func dialBottom(_ r: ScaleReading) -> String {
        switch r.verdict {
        case .noWeighIn: return "STEP ON"
        case .first: return "FIRST WEIGH-IN"
        case .steady: return "NO REAL CHANGE"
        case .mostlyWater: return "MOSTLY WATER"
        case .mostlyFood: return (r.changeLb ?? 0) > 0 ? "MOSTLY FOOD" : "MOSTLY REAL"
        case .longGap: return r.previousDate.map { "SINCE \($0.formatted(.dateTime.month(.abbreviated).day()).uppercased())" } ?? ""
        }
    }

    private func scaleNote(_ r: ScaleReading) -> String {
        guard let lb = r.latestLb, let date = r.latestDate else { return "Weigh in to get started." }
        let unit = settings.weightUnit.label
        let when = date == allSnapshots.last?.date ? "today" : "on \(date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))"
        let weight = "\(format(lb)) \(unit) \(when)."
        guard r.verdict == .mostlyWater || r.verdict == .mostlyFood, let food = r.foodLb else {
            return r.verdict == .mostlyWater ? "\(weight) That's too fast to be fat." : weight
        }
        if food * (r.changeLb ?? 0) <= 0 || format(abs(food)) == format(0) {
            return "\(weight) What you ate doesn't explain the change."
        }
        return "\(weight) What you ate explains about \(format(abs(food))) \(unit) of the change."
    }

    // MARK: - Food today

    private var foodCard: some View {
        let gap = calorieGapToday, over = gap > 0
        return VStack(alignment: .leading, spacing: 8) {
            if let tdee = trend.estimatedTDEE {
                let unit = settings.energyUnit == .kJ ? "kJ" : "calories"
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(energyDisplay(abs(gap)))
                        .font(Theme.slab(50))
                        .foregroundStyle(over ? Palette.red : Palette.ink)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text(over ? "\(unit) over\nyour target" : "\(unit) left\ntoday")
                        .font(Theme.text(16, .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                FoodBar(eaten: today?.caloriesEaten ?? 0, target: calorieTarget, burn: tdee)
                Text("\(energyDisplay(today?.caloriesEaten ?? 0)) eaten. The mark is your target, \(energyDisplay(calorieTarget)).")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if CalorieTarget.isHeld(maintenance: tdee, deficit: settings.dailyDeficitTarget) {
                    Text("Target held at \(energyDisplay(CalorieTarget.minimum)) \(settings.energyUnit.label). Going lower is a doctor's call.")
                        .font(Theme.secondaryFont)
                        .foregroundStyle(Palette.rust)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                waitingCard
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(corner: settings.cardShape.radius)
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 20)
    }

    private var waitingCard: some View {
        let needed = Trend.requiredWeighIns, have = max(0, needed - trend.calibrationDaysRemaining)
        return VStack(alignment: .leading, spacing: 10) {
            Text(waitingLabel).font(Theme.slab(22))
            if trend.isCalibrating {
                HStack(spacing: 5) {
                    ForEach(0..<needed, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 4)
                            .fill(i < have ? Palette.red : Palette.paperDeep)
                            .frame(height: 22)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("\(have) of \(needed) weigh-ins")
            }
            Text(maintenanceFooter)
                .font(Theme.text(16))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var waitingLabel: String {
        switch trend.status {
        case .needsWeighIns, .ready: return "Getting to know you"
        case .needsRecentWeighIns: return "Needs more weigh-ins"
        case .needsNewWeighIn: return "Needs a weigh-in"
        case .needsCalories: return "Needs a few days of food"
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
                    .font(Theme.text(12, .regular))
                    .foregroundStyle(Palette.onField)
                    .padding(.horizontal, 4)
                    .padding(.top, 12)
            }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 20)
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
        return "\(short) g short of your protein target today. Eating less than you burn can cost you muscle."
    }

    private var cardDivider: some View {
        Rectangle()
            .fill(Palette.inkFaint.opacity(0.5))
            .frame(height: Theme.hairline)
            .padding(.horizontal, 18)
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
                .font(Theme.text(18, .regular))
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
            Text("this week")
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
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
        .frame(minHeight: 56)
    }

    private var divLine: some View {
        Rectangle().fill(Palette.inkFaint.opacity(0.5)).frame(width: 0.5, height: 24)
    }

    private func macroBlock(label: String, grams: Double?, kcalPerG: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.text(11, .regular)).foregroundStyle(Palette.inkSecondary)
            Text(grams.map { "\(Int($0)) g" } ?? "—")
                .font(Theme.text(15, .regular))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }

    private func macroBlock(label: String, value: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(Theme.text(11, .regular)).foregroundStyle(Palette.inkSecondary)
            Text(value ?? "—")
                .font(Theme.text(15, .regular))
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
                    .font(Theme.text(15, .semibold))
                    .foregroundStyle(Palette.rust)
            } else if met {
                Image(systemName: "checkmark.circle.fill")
                    .font(Theme.text(18, .regular))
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
                    .font(Theme.text(15, .semibold))
                    .foregroundStyle(gap <= 0 ? Color.accentColor : Palette.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private func todayRow(label: String, value: String, trailing: AnyView, action: (() -> Void)?) -> some View {
        let name = Text(label).font(Theme.labelFont).foregroundStyle(Palette.inkSecondary)
        let number = Text(value).font(Theme.valueFont).foregroundStyle(Palette.ink)
        // With large text the name goes above its numbers, so none of them breaks in two.
        let content = ViewThatFits(in: .horizontal) {
            HStack { name; Spacer(minLength: 8); number; trailing }.lineLimit(1)
            VStack(alignment: .leading, spacing: 4) { name; HStack { number; trailing } }.lineLimit(1).padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 4) { name; number; trailing }.lineLimit(1).minimumScaleFactor(0.7).padding(.vertical, 10)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .frame(minHeight: settings.density.rowHeight)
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
            Text("Your weight, smoothed out").sectionLabel()
            timeframePicker
            Sparkline(values: visibleTrendWeights, lineWidth: 4)
                .frame(height: 84)
                .padding(.vertical, 4)
                .accessibilityElement()
                .accessibilityLabel("Weight trend, \(timeframe.rawValue) days, \(weightRangeLabel)")
            Text(weightRangeLabel)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
            if trend.estimatedTDEE != nil {
                Text("Food against your target").font(Theme.text(16, .bold)).padding(.top, 6)
                CalGapBars(gaps: dailyGaps, todayIndex: snapshots.count - 1) { idx in
                    guard idx < snapshots.count else { return }
                    detailDay = snapshots[idx]
                }
                .frame(height: 96)
                Text("Red is over, green is under. Today is last. Tap a day to fix it.")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(Palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(corner: settings.cardShape.radius)
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 20)
    }

    private var weightRangeLabel: String {
        let seen = visibleTrendWeights.compactMap { $0 }
        guard let from = seen.first, let to = seen.last else { return "No weigh-ins in these days." }
        return "From \(format(from)) to \(format(to)) \(settings.weightUnit.label)"
    }

    private var dailyGaps: [Int] {
        guard trend.estimatedTDEE != nil else { return Array(repeating: 0, count: snapshots.count) }
        // A day with nothing logged draws no bar. Counting it as zero eaten would paint it
        // as the largest deficit on the chart.
        return snapshots.map { $0.caloriesEaten.map { $0 - calorieTarget } ?? 0 }
    }

    // MARK: - What you burn

    private var maintenanceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("What you burn in a day").sectionLabel()
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(trend.estimatedTDEE.map { energyDisplay($0) } ?? "—")
                    .font(Theme.slab(44))
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(settings.energyUnit.label).font(Theme.text(16, .semibold))
            }
            .accessibilityElement(children: .combine)
            if let d = trend.tdeeDeltaFromLastWeek, d != 0 {
                Text("\(energyDisplay(abs(d))) \(d < 0 ? "lower" : "higher") than a week ago")
                    .font(Theme.text(16, .semibold))
            }
            Text(maintenanceFooter)
                .font(Theme.secondaryFont)
                .foregroundStyle(Palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if trend.estimatedTDEE != nil, reading.verdict == .mostlyWater {
                Text("Today's water moves this number too. Give it a few days.")
                    .font(Theme.text(15, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if trend.estimatedTDEE != nil, let p = trend.projected4WeekChangeLb {
                Hairline().padding(.vertical, 6)
                Text("At this week's rate, \(signedWeight(p)) \(settings.weightUnit.label) in four weeks.")
                    .font(Theme.text(16, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .paperCard(corner: settings.cardShape.radius)
        .padding(.horizontal, Theme.gutter)
        .padding(.bottom, 20)
    }

    private var maintenanceFooter: String {
        switch trend.status {
        case .needsWeighIns(let n):
            return "Need \(n) more \(n == 1 ? "weigh-in" : "weigh-ins") to work out what you burn."
        case .needsRecentWeighIns:
            return "Not enough recent weigh-ins to work out what you burn. It takes \(Trend.requiredWeighInsInWindow) within eight days, the latest from the past week."
        case .needsNewWeighIn:
            return "Weigh in to see what you burn. It only counts food logged before your latest weigh-in."
        case .needsCalories(let n):
            return "Need \(n) more \(n == 1 ? "day" : "days") of logged calories this week to work out what you burn."
        case .ready:
            return "Worked out from a week of food and your \(settings.smoothingDays)-day weight trend."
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
