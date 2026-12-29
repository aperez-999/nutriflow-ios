import Foundation
import Observation
import UserNotifications

/// The rest between sets. It runs on the phone rather than on a screen, so it carries on while
/// you're in another app or the phone is locked, and a notification says when it's over.
@MainActor @Observable
final class RestClock {
    static let shared = RestClock()

    struct Rest: Codable, Equatable {
        var ends: Date
        /// The whole rest, in seconds.
        var length: Int
        /// What was suggested, before any change of yours.
        let suggested: Int
        let exercise: String?
        let reason: String
        /// "Bench Press, set 3", for the notification.
        let next: String?
    }

    static let notificationID = "rest-over"
    static let currentKey = "rest.current"
    /// Rests you changed, by exercise, to start from next time.
    static let lengthsKey = "rest.lengths"
    static let step = 15
    /// One that ended this long ago, in seconds, is from an earlier workout.
    static let staleAfter: TimeInterval = 300
    static let range = 15...600

    private(set) var current: Rest? { didSet { defaults.set(try? JSONEncoder().encode(current), forKey: Self.currentKey) } }
    /// Notifications are off for the app, so the end can't reach a locked phone.
    private(set) var isSilent = false
    /// How many countdowns are showing: the sheet's can sit over Train's.
    @ObservationIgnored var shown = 0
    /// One is on screen, so its end needs a sound but no banner.
    var isOnScreen: Bool { shown > 0 }

    private let defaults: UserDefaults
    private let center: UNUserNotificationCenter?

    /// Tests leave out the notification center.
    init(defaults: UserDefaults = .standard, center: UNUserNotificationCenter? = .current(), now: Date = .now) {
        self.defaults = defaults
        self.center = center
        current = defaults.data(forKey: Self.currentKey).flatMap { try? JSONDecoder().decode(Rest?.self, from: $0) }
        if let current, now.timeIntervalSince(current.ends) > Self.staleAfter { self.current = nil }
    }

    /// Starts the rest after a set, at your own length for the exercise if you've changed it.
    func start(_ advice: RestAdvice, exercise: String?, next: String? = nil, now: Date = .now) {
        let own = exercise.flatMap { lengths[$0.lowercased()] }
        let length = own ?? advice.seconds
        current = Rest(ends: now.addingTimeInterval(Double(length)), length: length, suggested: advice.seconds, exercise: exercise,
                       reason: own != nil ? "Your usual for this" : advice.reason, next: next)
        notify()
    }

    /// Longer or shorter, now and for this exercise from here on.
    func change(by seconds: Int, now: Date = .now) {
        guard var rest = current else { return }
        let length = min(max(rest.length + seconds, Self.range.lowerBound), Self.range.upperBound)
        guard length != rest.length else { return }
        rest.ends = max(rest.ends, now).addingTimeInterval(Double(length - rest.length))
        rest.length = length
        current = rest
        if let key = rest.exercise?.lowercased() {
            var lengths = lengths
            lengths[key] = length == rest.suggested ? nil : length
            defaults.set(lengths, forKey: Self.lengthsKey)
        }
        notify()
    }

    /// Skipped, over and seen, or the workout is done.
    func stop() {
        guard current != nil else { return }
        current = nil
        clearNotification()
    }

    private var lengths: [String: Int] { defaults.dictionary(forKey: Self.lengthsKey) as? [String: Int] ?? [:] }

    private func clearNotification() {
        center?.removePendingNotificationRequests(withIdentifiers: [Self.notificationID])
        center?.removeDeliveredNotifications(withIdentifiers: [Self.notificationID])
    }

    private func notify() {
        clearNotification()
        guard let center, let rest = current else { return }
        Task {
            // The first rest asks; after that this answers at once.
            let allowed = await Reminders.requestPermission(center: center)
            isSilent = !allowed
            // Skipped or changed while asking.
            guard allowed, current == rest, rest.ends.timeIntervalSinceNow > 0 else { return }
            let content = UNMutableNotificationContent()
            content.body = rest.next.map { "Rest’s over. Next is \($0)." } ?? "Rest’s over. Time for your next set."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: rest.ends.timeIntervalSinceNow, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: trigger))
            // Skipped while it was being added.
            if current == nil { clearNotification() }
        }
    }
}
