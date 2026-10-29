import Foundation
import UserNotifications

/// The three reminders, all local notifications: no server and no paid developer account.
/// Each is on or off with its own time, kept on this phone.
enum Reminder: String, CaseIterable, Identifiable {
    /// Every morning until today's check-in is in.
    case checkIn
    /// In the evening, only on days with nothing logged yet.
    case streak
    /// Sunday evening: the week to look back on.
    case weekly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .checkIn: "Morning check-in"
        case .streak: "Streak reminder"
        case .weekly: "Your week, on Sundays"
        }
    }

    var detail: String {
        switch self {
        case .checkIn: "So the verdict is ready when you are."
        case .streak: "Only on days with nothing logged yet."
        case .weekly: "How you ate, trained and recovered."
        }
    }

    // The check-in reminder keeps the keys it had before the other two existed.
    var enabledKey: String { self == .checkIn ? "reminder.enabled" : "reminder.\(rawValue).enabled" }
    var minutesKey: String { self == .checkIn ? "reminder.minutes" : "reminder.\(rawValue).minutes" }

    /// Minutes after midnight: 7:30, 8:00 pm, 6:00 pm.
    var defaultMinutes: Int {
        switch self {
        case .checkIn: 7 * 60 + 30
        case .streak: 20 * 60
        case .weekly: 18 * 60
        }
    }

    /// The tab a tap opens.
    var opens: String { self == .weekly ? "me" : "today" }
}

/// What the reminders should be, from the person's settings and their logs. Pure, so it can be
/// tested; `Reminders.apply` turns it into notifications.
struct ReminderPlan: Equatable {
    struct Item: Equatable {
        let id: String
        let reminder: Reminder
        /// A day and time; for the weekly one, a weekday and time that repeat.
        let when: DateComponents
        let repeats: Bool
        let title: String
        let body: String
    }

    /// Daily reminders are planned this many days ahead, and re-planned whenever the app opens.
    static let daysAhead = 7

    let items: [Item]

    struct Settings: Equatable {
        var enabled: Set<Reminder>
        var minutes: [Reminder: Int]
    }

    init(settings: Settings, rhythm: Rhythm, checkedInToday: Bool, now: Date, calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        var items: [Item] = []

        for offset in 0..<Self.daysAhead {
            let day = today.adding(days: offset, calendar: calendar)
            let start = day.startDate(calendar: calendar)
            for reminder in [Reminder.checkIn, .streak] where settings.enabled.contains(reminder) {
                let minutes = settings.minutes[reminder] ?? reminder.defaultMinutes
                guard let fire = calendar.date(byAdding: .minute, value: minutes, to: start), fire > now else { continue }
                if offset == 0 {
                    // Today's is skipped once it has nothing left to ask for.
                    if reminder == .checkIn && checkedInToday { continue }
                    if reminder == .streak && rhythm.activeDays.contains(today) { continue }
                }
                let (title, body) = Self.words(for: reminder, on: offset, rhythm: rhythm, today: today, calendar: calendar)
                items.append(Item(id: "\(reminder.rawValue)-\(day.rawValue)", reminder: reminder,
                                  when: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire),
                                  repeats: false, title: title, body: body))
            }
        }

        if settings.enabled.contains(.weekly) {
            let minutes = settings.minutes[.weekly] ?? Reminder.weekly.defaultMinutes
            items.append(Item(id: Reminder.weekly.rawValue, reminder: .weekly,
                              when: DateComponents(hour: minutes / 60, minute: minutes % 60, weekday: 1),
                              repeats: true, title: "Your week",
                              body: "How you ate, trained and recovered, on one card. Take a look before tomorrow."))
        }
        self.items = items
    }

    private static func words(for reminder: Reminder, on offset: Int, rhythm: Rhythm, today: DayKey, calendar: Calendar) -> (String, String) {
        switch reminder {
        case .checkIn:
            return ("Morning check-in", "How did you sleep, and how do you feel? Twenty seconds sets today’s verdict.")
        case .streak where offset == 0 && rhythm.atStake(today: today, calendar: calendar) > 0:
            let days = rhythm.atStake(today: today, calendar: calendar)
            let missedYesterday = !rhythm.activeDays.contains(today.adding(days: -1, calendar: calendar))
            return missedYesterday
                ? ("Keep your \(days)-day streak", "You missed yesterday, and one missed day is fine. Log anything today and it stays.")
                : ("Keep your \(days)-day streak", "Nothing logged yet today. One meal or a check-in keeps it going.")
        case .streak where offset == 0:
            return ("Nothing logged today", "One meal is enough to start a streak.")
        default:
            return ("Keep your streak going", "Nothing logged yet today. One meal or a check-in is enough.")
        }
    }
}

/// Puts a plan on the phone's notification center.
enum Reminders {
    /// Asks for permission (only the first time shows a prompt); false when the person said no.
    static func requestPermission(center: UNUserNotificationCenter = .current()) async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces every NutriFlow reminder with the plan.
    static func apply(_ plan: ReminderPlan, center: UNUserNotificationCenter = .current()) async {
        await clear(center: center)
        for item in plan.items {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.userInfo = ["opens": item.reminder.opens]
            let trigger = UNCalendarNotificationTrigger(dateMatching: item.when, repeats: item.repeats)
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    /// Removes them all (signing out, or turning them off).
    static func clear(center: UNUserNotificationCenter = .current()) async {
        let ours = await center.pendingNotificationRequests().map(\.identifier).filter(isOurs)
        center.removePendingNotificationRequests(withIdentifiers: ours)
    }

    /// Once something is logged, a reminder still showing has done its job.
    static func clearDelivered(center: UNUserNotificationCenter = .current()) async {
        let ours = await center.deliveredNotifications().map(\.request.identifier).filter(isOurs)
        center.removeDeliveredNotifications(withIdentifiers: ours)
    }

    private static func isOurs(_ id: String) -> Bool {
        Reminder.allCases.contains { id == $0.rawValue || id.hasPrefix("\($0.rawValue)-") }
            || id == "morning-check-in"
    }

    /// The settings as stored on this phone.
    static func settings(_ defaults: UserDefaults = .standard) -> ReminderPlan.Settings {
        var enabled = Set<Reminder>()
        var minutes: [Reminder: Int] = [:]
        for reminder in Reminder.allCases {
            if defaults.bool(forKey: reminder.enabledKey) { enabled.insert(reminder) }
            minutes[reminder] = defaults.object(forKey: reminder.minutesKey) as? Int ?? reminder.defaultMinutes
        }
        return .init(enabled: enabled, minutes: minutes)
    }

    /// "7:30 AM", in the phone's own clock style.
    static func timeText(minutes: Int) -> String {
        let date = Calendar.current.date(from: DateComponents(hour: minutes / 60, minute: minutes % 60)) ?? .now
        return date.formatted(date: .omitted, time: .shortened)
    }
}
