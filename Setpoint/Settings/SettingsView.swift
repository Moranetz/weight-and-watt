import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var health: HealthStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "heart.text.square.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Color.pink)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Health")
                                .font(.system(size: 16, weight: .medium))
                            Text(healthStatus)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(healthAction) {
                            Task { await health.requestAuthorization() }
                        }
                        .font(.system(size: 14, weight: .medium))
                        .disabled(health.auth == .requesting || health.auth == .unavailable)
                    }
                    Toggle("Use demo data", isOn: $settings.demoMode)
                } header: {
                    Text("Data source")
                } footer: {
                    Text("Setpoint reads steps, weight, and dietary energy from Health. Demo mode uses synthetic 30-day data so you can see the dashboard before connecting.")
                }

                Section("Units") {
                    Picker("Weight", selection: Binding(
                        get: { settings.weightUnit },
                        set: { settings.weightUnit = $0 })) {
                        ForEach(WeightUnit.allCases) { Text($0.label).tag($0) }
                    }
                    Picker("Energy", selection: Binding(
                        get: { settings.energyUnit },
                        set: { settings.energyUnit = $0 })) {
                        ForEach(EnergyUnit.allCases) { Text($0.label).tag($0) }
                    }
                }

                Section("Goals") {
                    Stepper("Step goal: \(settings.stepGoal.formatted())",
                            value: $settings.stepGoal, in: 2000...20000, step: 500)
                    Stepper("Daily deficit: \(settings.dailyDeficitTarget) \(settings.energyUnit.label)",
                            value: $settings.dailyDeficitTarget, in: 0...1000, step: 50)
                    Stepper("Smoothing window: \(settings.smoothingDays) d",
                            value: $settings.smoothingDays, in: 3...21)
                }

                Section("Accent") {
                    HStack(spacing: 14) {
                        ForEach(AccentChoice.allCases) { choice in
                            Button {
                                settings.accent = choice
                            } label: {
                                Circle()
                                    .fill(choice.color)
                                    .frame(width: 28, height: 28)
                                    .overlay(
                                        Circle()
                                            .stroke(Color.primary,
                                                    lineWidth: settings.accent == choice ? 1.5 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice.label)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var healthStatus: String {
        switch health.auth {
        case .unknown: return "Not connected"
        case .requesting: return "Requesting access…"
        case .authorized:
            let n = health.snapshots.compactMap { $0.weightLb }.count
            return "Connected · \(n) weigh-ins"
        case .denied: return "Denied — enable in iOS Settings"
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
