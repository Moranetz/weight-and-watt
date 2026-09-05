import Foundation
import UserNotifications

enum Reminders {
    static let id = "weightAndWatt.weighIn.daily"

    /// Returns false when the reminder could not be scheduled because notifications are off.
    /// Fleet round 114 (2026-09-05): this returned quietly, so the switch stayed on and the hour
    /// stepper appeared beneath it, describing a daily weigh-in reminder that could never fire.
    @discardableResult
    static func apply(enabled: Bool, hour: Int) async -> Bool {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return true
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }
        let content = UNMutableNotificationContent()
        content.title = "Weigh-in"
        content.body = "Step on. The faster you log, the smaller the noise."
        content.sound = .default
        var date = DateComponents()
        date.hour = hour
        date.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: date, repeats: true)
        let req = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        center.removePendingNotificationRequests(withIdentifiers: [id])
        do {
            try await center.add(req)
            return true
        } catch {
            return false
        }
    }
}
