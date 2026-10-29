import Observation
import UserNotifications

/// Where a tapped reminder should open the app (Today, or Me for the week), and how reminders
/// show while the app is open: as a banner, like anywhere else.
@Observable
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    /// "today" or "me", until the tab bar has gone there.
    var opens: String?

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let tab = response.notification.request.content.userInfo["opens"] as? String
        await MainActor.run { opens = tab }
    }
}
