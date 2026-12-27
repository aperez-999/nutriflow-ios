import Foundation

/// Which days had anything logged: a meal, a workout or a check-in. Counted as days out of the
/// last seven, so one missed day is one day and never a start from zero.
struct Rhythm: Equatable {
    let activeDays: Set<DayKey>

    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], today: DayKey, calendar: Calendar = .current) {
        activeDays = Set(meals.map { DayKey($0.date, calendar: calendar) })
            .union(workouts.map { DayKey($0.date, calendar: calendar) })
            .union(checkIns.map(\.dayKey))
            .filter { $0 <= today }
    }

    /// Days logged of the last seven. Until today has something it isn't counted as missed:
    /// the seven end yesterday.
    func daysOfLastSeven(today: DayKey, calendar: Calendar = .current) -> Int {
        let last = activeDays.contains(today) ? today : today.adding(days: -1, calendar: calendar)
        return (0..<7).filter { activeDays.contains(last.adding(days: -$0, calendar: calendar)) }.count
    }

    /// Days logged this calendar month, up to today.
    func daysThisMonth(today: DayKey) -> Int {
        let month = today.rawValue.prefix(7)
        return activeDays.filter { $0.rawValue.hasPrefix(month) }.count
    }

    /// The last `count` weeks as rows of seven days, from `start`, ending with this week.
    static func weeks(_ count: Int, through today: DayKey, startingOn start: WeekStart = .monday,
                      calendar: Calendar = .current) -> [[DayKey]] {
        let first = start.start(of: today, calendar: calendar).adding(days: -7 * (count - 1), calendar: calendar)
        return (0..<count).map { week in
            (0..<7).map { first.adding(days: week * 7 + $0, calendar: calendar) }
        }
    }
}
