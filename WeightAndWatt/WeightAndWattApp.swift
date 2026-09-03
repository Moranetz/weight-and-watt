import SwiftUI

@main
struct WeightAndWattApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var health = HealthStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        DebugLaunch.applyOnboardingAndHealthOverrides()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if settings.onboardingComplete {
                    DashboardView()
                } else {
                    OnboardingView()
                }
            }
            .environmentObject(settings)
            .environmentObject(health)
            .tint(settings.accent.color)
            .task {
                if let cached = DemoStore.shared.load() { _ = cached }
                #if DEBUG
                if DebugLaunch.isHealthEmptyOverride {
                    health.debugForceEmptyAuthorized()
                    return
                }
                #endif
                if !settings.demoMode && settings.onboardingComplete {
                    await health.requestAuthorization()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { drainQuickIntentQueue() }
            }
        }
    }

    private func drainQuickIntentQueue() {
        let pending = QuickIntentQueue.drainAll()
        guard !pending.isEmpty else { return }
        Task { @MainActor in
            for action in pending {
                switch action {
                case .addCalories(let amount):
                    if settings.demoMode {
                        DemoStore.shared.appendCaloriesToToday(amount, settings: settings)
                    } else {
                        let cur = (health.snapshots.last?.caloriesEaten ?? 0)
                        await health.saveCalories(kcal: cur + amount)
                    }
                    Haptics.confirm()
                case .openWeighIn:
                    NotificationCenter.default.post(name: .weightAndWattOpenWeighIn, object: nil)
                }
            }
        }
    }
}

extension Notification.Name {
    static let weightAndWattOpenWeighIn = Notification.Name("weightAndWattOpenWeighIn")
}
