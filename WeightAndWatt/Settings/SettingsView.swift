import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                #if DEBUG
                // -wwReminderDenied also lifts this block to the top so a capture can see it.
                // It normally sits below the fold in this sheet, and the settings sheet has no
                // scroll hook. Learned on Reckon the same day, after four failed attempts to
                // scroll a capture down to an equivalent row: move the block, not the viewport.
                if reminderDenied { reminderBlock }
                #endif
                topBar
                healthBlock
                section("Units")
                unitsBlock
                section("Goals")
                goalsBlock
                section("Macros")
                macrosBlock
                section("Appearance")
                appearanceBlock
                section("Reminders")
                reminderBlock
                section("Data")
                dataBlock
                Spacer(minLength: 60)
            }
        }
        .background(BlueField())
        .preferredColorScheme(.light)
        .foregroundStyle(Palette.ink)
    }

    private var topBar: some View {
        HStack {
            Text("Settings")
                .font(Theme.titleFont)
            Spacer()
            Button("Done") {
                Haptics.tap()
                dismiss()
            }
            .font(Theme.text(17, .semibold))
            .frame(minHeight: 44)
        }
        .foregroundStyle(Palette.onField)
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    private func section(_ title: String) -> some View {
        HStack {
            Text(title).sectionLabel(onField: true)
            Spacer()
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 28)
        .padding(.bottom, 12)
    }

    // MARK: blocks

    private var healthBlock: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: settings.paused ? "pause.circle.fill" : "play.circle.fill")
                    .font(Theme.text(22, .regular))
                    .foregroundStyle(settings.paused ? Palette.rust : Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Vacation mode")
                        .font(Theme.text(16, .medium))
                    Text(settings.paused ? "Protein warning hidden. Your number still updates" : "Hides the protein warning while you\u{2019}re away")
                        .font(Theme.text(13, .regular))
                        .foregroundStyle(Palette.inkSecondary)
                }
                Spacer()
                Toggle("", isOn: $settings.paused).labelsHidden()
            }
            HStack(spacing: 12) {
                Image(systemName: "heart.text.square.fill")
                    .font(Theme.text(22, .regular))
                    .foregroundStyle(Palette.crustDeep)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Apple Health")
                        .font(Theme.text(16, .medium))
                    Text(healthStatus)
                        .font(Theme.text(13, .regular))
                        .foregroundStyle(Palette.inkSecondary)
                }
                Spacer()
                Button(healthAction) {
                    Haptics.tap()
                    if health.auth == .denied {
                        health.openIOSSettings()
                    } else {
                        Task { await health.requestAuthorization() }
                    }
                }
                .font(Theme.text(14, .medium))
                .disabled(health.auth == .requesting || health.auth == .unavailable)
            }
            HStack {
                Text("Show sample data")
                    .font(Theme.labelFont)
                Spacer()
                Toggle("", isOn: $settings.demoMode)
                    .labelsHidden()
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
        .padding(.top, 4)
    }

    private var unitsBlock: some View {
        VStack(spacing: 0) {
            segmentedRow(label: "Weight",
                         selection: Binding(get: { settings.weightUnit }, set: { settings.weightUnit = $0 }),
                         options: WeightUnit.allCases) { $0.label }
            divider
            segmentedRow(label: "Energy",
                         selection: Binding(get: { settings.energyUnit }, set: { settings.energyUnit = $0 }),
                         options: EnergyUnit.allCases) { $0.label }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    private var goalsBlock: some View {
        VStack(spacing: 0) {
            stepperRow(label: "Step goal",
                       value: settings.stepGoal.formatted(),
                       inc: { settings.stepGoal = min(20000, settings.stepGoal + 500) },
                       dec: { settings.stepGoal = max(2000, settings.stepGoal - 500) })
            divider
            stepperRow(label: "Daily deficit",
                       value: "\(settings.energyUnit.fromKcal(settings.dailyDeficitTarget)) \(settings.energyUnit.label)",
                       inc: { settings.dailyDeficitTarget = min(1000, settings.dailyDeficitTarget + 50) },
                       dec: { settings.dailyDeficitTarget = max(0, settings.dailyDeficitTarget - 50) })
            divider
            stepperRow(label: "Smoothing",
                       value: "\(settings.smoothingDays) days",
                       inc: { settings.smoothingDays = min(21, settings.smoothingDays + 1) },
                       dec: { settings.smoothingDays = max(3, settings.smoothingDays - 1) })
            divider
            stepperRow(label: "Day starts at",
                       value: String(format: "%02d:00", settings.dayCutoffHour),
                       inc: { settings.dayCutoffHour = min(8, settings.dayCutoffHour + 1) },
                       dec: { settings.dayCutoffHour = max(0, settings.dayCutoffHour - 1) })
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    private var macrosBlock: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Track protein")
                    .font(Theme.labelFont)
                Spacer()
                Toggle("", isOn: $settings.showMacros).labelsHidden()
            }
            .frame(minHeight: 48)
            if settings.showMacros {
                divider
                segmentedRow(label: "Activity",
                             selection: Binding(get: { settings.activity }, set: { settings.activity = $0 }),
                             options: ActivityLevel.allCases) { $0.label }
                divider
                stepperRow(label: "Protein per kg",
                           value: String(format: "%.1f g", settings.proteinPerKg),
                           inc: { settings.proteinPerKg = min(2.4, settings.proteinPerKg + 0.1) },
                           dec: { settings.proteinPerKg = max(0.8, settings.proteinPerKg - 0.1) })
                Text("Protein a day for each kilogram you weigh: 1.2 g if you\u{2019}re sedentary, 1.6 if you\u{2019}re active, 2.2 for an athlete. From Hector & Phillips (2018), the ISSN position stand (2017) and Helms (2014). Not medical advice. Aim lower if you have kidney disease.")
                    .font(Theme.text(11, .regular))
                    .foregroundStyle(Palette.inkSecondary)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    private var appearanceBlock: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Accent")
                    .font(Theme.labelFont)
                Spacer()
                HStack(spacing: 12) {
                    ForEach(AccentChoice.allCases) { choice in
                        Button {
                            Haptics.soft()
                            settings.accent = choice
                        } label: {
                            Circle()
                                .fill(choice.color)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Circle()
                                        .stroke(Palette.ink,
                                                lineWidth: settings.accent == choice ? 1.5 : 0)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(choice.label)
                    }
                }
            }
            .frame(minHeight: 48)
            divider
            segmentedRow(label: "Card shape",
                         selection: Binding(get: { settings.cardShape }, set: { settings.cardShape = $0 }),
                         options: CardShape.allCases) { $0.label }
            divider
            segmentedRow(label: "Density",
                         selection: Binding(get: { settings.density }, set: { settings.density = $0 }),
                         options: Density.allCases) { $0.label }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    /// Set when the system refuses, so a switch turning itself back off has a reason beside it.
    /// -wwReminderDenied 1 reaches the state, since the refusal cannot be driven headlessly.
    #if DEBUG
    @State private var reminderDenied = UserDefaults.standard.bool(forKey: "wwReminderDenied")
    #else
    @State private var reminderDenied = false
    #endif

    private var reminderBlock: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Daily weigh-in reminder")
                    .font(Theme.labelFont)
                Spacer()
                Toggle("", isOn: Binding(get: { settings.reminderEnabled },
                                          set: { newValue in
                    settings.reminderEnabled = newValue
                    Task {
                        let scheduled = await Reminders.apply(enabled: newValue, hour: settings.reminderHour)
                        await MainActor.run {
                            reminderDenied = newValue && !scheduled
                            if reminderDenied { settings.reminderEnabled = false }
                        }
                    }
                }))
                    .labelsHidden()
            }
            .frame(minHeight: 48)
            if reminderDenied {
                Text("Notifications are off for Weight & Watt, so the reminder cannot arrive. Settings, then Weight & Watt, will turn them on.")
                    .font(Theme.secondaryFont)
                    .foregroundStyle(Palette.rust)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 8)
            }
            if settings.reminderEnabled {
                divider
                stepperRow(label: "At",
                           value: String(format: "%02d:00", settings.reminderHour),
                           inc: {
                    settings.reminderHour = min(23, settings.reminderHour + 1)
                    Task { await Reminders.apply(enabled: true, hour: settings.reminderHour) }
                },
                           dec: {
                    settings.reminderHour = max(0, settings.reminderHour - 1)
                    Task { await Reminders.apply(enabled: true, hour: settings.reminderHour) }
                })
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    private var dataBlock: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Export CSV")
                    .font(Theme.labelFont)
                Spacer()
                ShareLink(item: Exporter.csv(settings.demoMode ? (DemoStore.shared.load() ?? MockData.ninetyDays()) : health.snapshots, sample: settings.demoMode),
                          preview: SharePreview(Exporter.name(sample: settings.demoMode))) {
                    Text("Share")
                        .font(Theme.text(14, .medium))
                }
            }
            .frame(minHeight: 48)
            #if DEBUG
            divider
            HStack {
                Text("Seed Health with demo data")
                    .font(Theme.labelFont)
                Spacer()
                Button("Seed") {
                    Haptics.tap()
                    Task { await health.seedDemoSamples() }
                }
                .font(Theme.text(14, .medium))
                .disabled(health.auth != .authorized)
            }
            .frame(minHeight: 48)
            #endif
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .paperCard(corner: 14)
        .padding(.horizontal, Theme.gutter)
    }

    // MARK: helpers

    private var divider: some View {
        Rectangle()
            .fill(Palette.inkFaint.opacity(0.5))
            .frame(height: Theme.hairline)
    }

    private func segmentedRow<T: Hashable & Identifiable>(label: String, selection: Binding<T>, options: [T], title: @escaping (T) -> String) -> some View {
        let buttons = Group {
                ForEach(options) { opt in
                    Button {
                        Haptics.soft()
                        selection.wrappedValue = opt
                    } label: {
                        Text(title(opt))
                            .font(Theme.text(13, .medium))
                            .lineLimit(1).fixedSize()
                            .padding(.horizontal, 9).padding(.vertical, 7)
                            .background(
                                Capsule()
                                    .fill(selection.wrappedValue == opt ? Palette.gold : .clear)
                            )
                            .foregroundStyle(Palette.ink)
                    }
                    .buttonStyle(.plain)
                }
            }
        return ViewThatFits(in: .horizontal) {
            HStack { Text(label).font(Theme.labelFont).fixedSize(); Spacer(minLength: 8); HStack(spacing: 2) { buttons } }
            VStack(alignment: .leading, spacing: 4) { Text(label).font(Theme.labelFont); HStack(spacing: 2) { buttons } }
            VStack(alignment: .leading, spacing: 4) { Text(label).font(Theme.labelFont); buttons }.padding(.vertical, 8)
        }
        .frame(minHeight: 48)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stepperRow(label: String, value: String, inc: @escaping () -> Void, dec: @escaping () -> Void) -> some View {
        let name = Text(label).font(Theme.labelFont).lineLimit(1)
        let number = Text(value).font(Theme.valueFont).foregroundStyle(Palette.inkSecondary).lineLimit(1)
        let buttons = HStack(spacing: 0) {
            Button { Haptics.soft(); dec() } label: {
                Image(systemName: "minus").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Lower \(label.lowercased())")
            Rectangle().fill(Palette.inkFaint).frame(width: Theme.hairline, height: 20)
            Button { Haptics.soft(); inc() } label: {
                Image(systemName: "plus").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Raise \(label.lowercased())")
        }
        .background(Capsule().fill(Palette.paperDeep))
        .buttonStyle(.plain)
        return ViewThatFits(in: .horizontal) {
            HStack { name; Spacer(minLength: 8); number.padding(.trailing, 8); buttons }
            VStack(alignment: .leading, spacing: 6) { name; HStack { number; Spacer(minLength: 8); buttons } }.padding(.vertical, 8)
        }
        .frame(minHeight: 56)
    }

    private var healthStatus: String {
        switch health.auth {
        case .unknown: return "Not connected"
        case .requesting: return "Requesting…"
        case .authorized:
            let n = health.snapshots.compactMap { $0.weightLb }.count
            return health.savingRefused ? "Can't save to Health · \(n) weigh-ins read" : "Connected · \(n) weigh-ins"
        case .denied: return "Denied. Enable in iOS Settings"
        case .unavailable: return "Not available on this device"
        }
    }

    private var healthAction: String {
        switch health.auth {
        case .authorized: return "Refresh"
        case .denied: return "Settings"
        default: return "Connect"
        }
    }
}
