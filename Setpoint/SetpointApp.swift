import SwiftUI

@main
struct SetpointApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var health = HealthStore()

    var body: some Scene {
        WindowGroup {
            DashboardView()
                .environmentObject(settings)
                .environmentObject(health)
                .tint(settings.accent.color)
                .task {
                    if !settings.demoMode {
                        await health.requestAuthorization()
                    }
                }
        }
    }
}
