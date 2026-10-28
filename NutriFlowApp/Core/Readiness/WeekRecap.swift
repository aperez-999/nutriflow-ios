import Foundation

/// The last seven days at a glance, for the shareable week card: each day's verdict, what was
/// eaten against that day's target, and whether there was training.
struct WeekRecap: Equatable {
    struct Day: Equatable, Identifiable {
        let day: DayKey
        let level: Readiness.Level
        let calories: Double
        let target: Int
        let trained: Bool

        var id: DayKey { day }
    }

    let days: [Day]
    let streak: Int

    var workouts: Int { days.filter(\.trained).count }

    func count(_ level: Readiness.Level) -> Int { days.filter { $0.level == level }.count }

    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], goals: User.Goals,
         now: Date = .now, calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        days = (0..<7).reversed().map { back in
            let day = today.adding(days: -back, calendar: calendar)
            // Each day as it stood that evening (or now, for today).
            let evening = back == 0 ? now
                : calendar.date(bySettingHour: 20, minute: 0, second: 0, of: day.startDate(calendar: calendar)) ?? now
            let readiness = Readiness(meals: meals.filter { $0.date <= evening },
                                      workouts: workouts.filter { $0.date <= evening },
                                      checkIn: checkIns.first { $0.dayKey == day }, now: evening, calendar: calendar)
            let eaten = meals.filter { DayKey($0.date, calendar: calendar) == day }.reduce(0) { $0 + $1.calories }
            return Day(day: day, level: readiness.level, calories: eaten,
                       target: FuelTargets.today(goals: goals, level: readiness.level).calories,
                       trained: workouts.contains { DayKey($0.date, calendar: calendar) == day })
        }
        streak = Rhythm(meals: meals, workouts: workouts, checkIns: checkIns, today: today, calendar: calendar).current
    }
}
