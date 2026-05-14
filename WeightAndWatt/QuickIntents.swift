import AppIntents
import Foundation

/// Adds calories to today's bucket. Runs in the foreground so the iOS Health auth
/// dialog (if needed) and HealthKit write can complete reliably.
struct QuickAddCalories: AppIntent {
    static var title: LocalizedStringResource = "Add Calories"
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Amount") var amount: Int

    init() { amount = 250 }
    init(amount: Int) { self.amount = amount }

    func perform() async throws -> some IntentResult {
        QuickIntentQueue.enqueue(.addCalories(amount))
        return .result()
    }
}

/// Opens the weigh-in sheet pre-focused.
struct QuickWeighIn: AppIntent {
    static var title: LocalizedStringResource = "Log Weigh-in"
    static var openAppWhenRun: Bool = true

    init() {}

    func perform() async throws -> some IntentResult {
        QuickIntentQueue.enqueue(.openWeighIn)
        return .result()
    }
}

enum QuickIntentAction: Codable, Equatable {
    case addCalories(Int)
    case openWeighIn
}

/// File-based queue in the App Group container so the widget extension's intent
/// process can drop work that the host app picks up on next foreground.
enum QuickIntentQueue {
    static let appGroup = "group.com.melmarion.weightandwatt"
    static var url: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appendingPathComponent("quick_intent_queue.json")
    }

    static func enqueue(_ action: QuickIntentAction) {
        guard let url else { return }
        var existing: [QuickIntentAction] = []
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([QuickIntentAction].self, from: data) {
            existing = decoded
        }
        existing.append(action)
        if let data = try? JSONEncoder().encode(existing) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func drainAll() -> [QuickIntentAction] {
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        let actions = (try? JSONDecoder().decode([QuickIntentAction].self, from: data)) ?? []
        try? FileManager.default.removeItem(at: url)
        return actions
    }
}
