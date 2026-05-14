import SwiftUI

@main
struct WeightAndWattApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var health = HealthStore()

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
                if !settings.demoMode && settings.onboardingComplete {
                    await health.requestAuthorization()
                }
            }
        }
    }
}
