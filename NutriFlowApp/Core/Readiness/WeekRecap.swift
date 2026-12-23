import Foundation

/// The last seven days at a glance, for the shareable week card: what was eaten against the
/// target each day, and whether there was training.
struct WeekRecap: Equatable {
    struct Day: Equatable, Identifiable {
        let day: DayKey
        let calories: Double
        let target: Int
        let trained: Bool

        var id: DayKey { day }
    }

    let days: [Day]
    let streak: Int

    var workouts: Int { days.filter(\.trained).count }

    /// Days with a meal or a workout.
    var logged: Int { days.filter { $0.calories > 0 || $0.trained }.count }

    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], goals: User.Goals,
         now: Date = .now, calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        days = (0..<7).reversed().map { back in
            let day = today.adding(days: -back, calendar: calendar)
            let eaten = meals.filter { DayKey($0.date, calendar: calendar) == day }.reduce(0) { $0 + $1.calories }
            return Day(day: day, calories: eaten, target: goals.dailyCalories,
                       trained: workouts.contains { DayKey($0.date, calendar: calendar) == day })
        }
        streak = Rhythm(meals: meals, workouts: workouts, checkIns: checkIns, today: today, calendar: calendar).current
    }
}
