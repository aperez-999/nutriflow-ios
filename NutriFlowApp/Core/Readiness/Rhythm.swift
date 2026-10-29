import Foundation

/// The rhythm of showing up: which days had anything logged (a meal, a workout or a
/// check-in), the streak, and the best one so far. A streak forgives one missed day; two
/// in a row end it. Today doesn't break a streak until it is over.
struct Rhythm: Equatable {
    let activeDays: Set<DayKey>
    let current: Int
    let best: Int

    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], today: DayKey, calendar: Calendar = .current) {
        let active = Set(meals.map { DayKey($0.date, calendar: calendar) })
            .union(workouts.map { DayKey($0.date, calendar: calendar) })
            .union(checkIns.map(\.dayKey))
            .filter { $0 <= today }
        activeDays = active
        current = Self.streak(ending: today, in: active, calendar: calendar)
        best = max(current, Self.longestStreak(in: active, through: today, calendar: calendar))
    }

    /// The streak days already behind `today` that logging today would keep: with one missed
    /// day forgiven, a streak that reads 0 this evening can still be there tomorrow.
    func atStake(today: DayKey, calendar: Calendar = .current) -> Int {
        max(Self.streak(ending: today, in: activeDays.union([today]), calendar: calendar) - 1, 0)
    }

    /// Days logged this calendar month, up to today.
    func daysThisMonth(today: DayKey) -> Int {
        let month = today.rawValue.prefix(7)
        return activeDays.filter { $0.rawValue.hasPrefix(month) }.count
    }

    /// The last `count` weeks as rows of seven days, Monday first, ending with this week.
    static func weeks(_ count: Int, through today: DayKey, calendar: Calendar = .current) -> [[DayKey]] {
        // Monday is 2 in the Gregorian weekday numbering.
        let weekday = calendar.component(.weekday, from: today.startDate(calendar: calendar))
        let monday = today.adding(days: -((weekday + 5) % 7), calendar: calendar)
        let first = monday.adding(days: -7 * (count - 1), calendar: calendar)
        return (0..<count).map { week in
            (0..<7).map { first.adding(days: week * 7 + $0, calendar: calendar) }
        }
    }

    private static func streak(ending today: DayKey, in active: Set<DayKey>, calendar: Calendar) -> Int {
        var cursor = active.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        var streak = 0
        var missedInRow = 0
        for _ in 0..<365 {
            if active.contains(cursor) {
                streak += 1
                missedInRow = 0
            } else {
                missedInRow += 1
                if missedInRow >= 2 || streak == 0 { break }
            }
            cursor = cursor.adding(days: -1, calendar: calendar)
        }
        return streak
    }

    /// The same rule, walked forward over the last two years.
    private static func longestStreak(in active: Set<DayKey>, through today: DayKey, calendar: Calendar) -> Int {
        guard let first = active.min() else { return 0 }
        var cursor = max(first, today.adding(days: -730, calendar: calendar))
        var run = 0
        var best = 0
        var missedInRow = 0
        while cursor <= today {
            if active.contains(cursor) {
                run += 1
                missedInRow = 0
                best = max(best, run)
            } else {
                missedInRow += 1
                if missedInRow >= 2 { run = 0 }
            }
            cursor = cursor.adding(days: 1, calendar: calendar)
        }
        return best
    }
}
