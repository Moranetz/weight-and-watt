#if DEBUG
import Foundation

/// Launch-argument bootstrap for fleet-loop capture rounds and local QA only.
/// Compiled out of every Release build by the `#if DEBUG` around this whole file.
/// Lets a capture script reach onboarding-complete states and every main sheet
/// without tapping through the app by hand.
///
/// Recognized arguments:
///   -wwSkipOnboarding     mark onboarding complete before the first render
///   -wwHealthEmpty        force real (non-demo) mode with zero Health data,
///                         bypassing the actual HealthKit permission prompt —
///                         this is the true "day one" a real user sees
///   -wwDemoSeeded         force demo mode back on (undoes -wwHealthEmpty from
///                         a previous launch, since these flags persist to disk)
///   -wwShowSheet <name>   auto-present one sheet on the dashboard:
///                         settings | history | weighin | calories | daydetail
///   -wwScrollTo <id>      scroll the dashboard to a named anchor before the
///                         first screenshot (currently: maintenanceHero) — the
///                         brass dial sits below the fold on most devices.
enum DebugLaunch {
    private static let args = ProcessInfo.processInfo.arguments

    private static func flag(_ name: String) -> Bool { args.contains(name) }

    private static func value(for name: String) -> String? {
        guard let idx = args.firstIndex(of: name), idx + 1 < args.count else { return nil }
        return args[idx + 1]
    }

    static var isHealthEmptyOverride: Bool { flag("-wwHealthEmpty") }
    static var sheetToShow: String? { value(for: "-wwShowSheet") }
    static var scrollTarget: String? { value(for: "-wwScrollTo") }

    /// Applied once, in WeightAndWattApp.init(), before the first view renders.
    static func applyOnboardingAndHealthOverrides() {
        if flag("-wwSkipOnboarding") {
            UserDefaults.standard.set(true, forKey: "onboardingComplete")
        }
        if flag("-wwHealthEmpty") {
            UserDefaults.standard.set(false, forKey: "demoMode")
        }
        if flag("-wwDemoSeeded") {
            UserDefaults.standard.set(true, forKey: "demoMode")
        }
    }
}
#endif
