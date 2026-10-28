import SwiftUI
import UserNotifications

/// Light, dark, or whatever the phone uses. Kept on this phone.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "Device"
    case light = "Light"
    case dark = "Dark"

    static let storageKey = "appearance"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The morning check-in reminder: one local notification a day at the time the user picks.
/// Local notifications need no server and no paid developer account.
enum CheckInReminder {
    static let identifier = "morning-check-in"
    static let enabledKey = "reminder.enabled"
    static let minutesKey = "reminder.minutes"
    /// 7:30, as minutes after midnight.
    static let defaultMinutes = 7 * 60 + 30

    /// Asks for permission the first time; false when the user said no.
    static func schedule(atMinutes minutes: Int, center: UNUserNotificationCenter = .current()) async -> Bool {
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return false }

        let content = UNMutableNotificationContent()
        content.title = "Morning check-in"
        content.body = "Twenty seconds: how did you sleep, and how do you feel? It sets today’s verdict."
        content.sound = .default

        let time = DateComponents(hour: minutes / 60, minute: minutes % 60)
        let request = UNNotificationRequest(identifier: identifier, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancel(center: UNUserNotificationCenter = .current()) {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    /// Once today's check-in is saved, today's reminder has done its job.
    static func clearDelivered(center: UNUserNotificationCenter = .current()) {
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }

    /// "7:30 AM", in the phone's own clock style.
    static func timeText(minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
