import Foundation
import UserNotifications

enum Reminders {
    static let id = "weightAndWatt.weighIn.daily"

    static func apply(enabled: Bool, hour: Int) async {
        let center = UNUserNotificationCenter.current()
        if !enabled {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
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
        try? await center.add(req)
    }
}
