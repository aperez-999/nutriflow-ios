import Foundation

/// Everything Today shows, computed from the logs: the website's `dashboardUtils.js`.
struct DaySummary: Equatable {
    let day: DayKey
    let readiness: Readiness
    let checkIn: CheckIn?
    let calories: Double
    let protein: Double
    /// Sessions in the last 7 days (rolling, not calendar week).
    let weeklyWorkouts: Int
    /// Of the last seven days, how many had anything logged.
    let daysLogged: Int
    /// Today's meals and workouts, newest first.
    let meals: [Meal]
    let workouts: [Workout]

    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], goals: User.Goals,
         now: Date = .now, calendar: Calendar = .current) {
        let today = DayKey(now, calendar: calendar)
        // Meals planned for later days don't count toward today.
        let meals = meals.filter { DayKey($0.date, calendar: calendar) <= today }
        let workouts = workouts.filter { DayKey($0.date, calendar: calendar) <= today }
        let checkIn = checkIns.first { $0.dayKey == today }
        let todaysMeals = meals.filter { DayKey($0.date, calendar: calendar) == today }.sorted { $0.date > $1.date }
        let readiness = Readiness(meals: meals, workouts: workouts, checkIn: checkIn, now: now, calendar: calendar)
        let calories = todaysMeals.reduce(0) { $0 + $1.calories }
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now

        self.day = today
        self.readiness = readiness
        self.checkIn = checkIn
        self.calories = calories
        self.protein = todaysMeals.reduce(0) { $0 + $1.protein }
        self.weeklyWorkouts = workouts.filter { $0.date >= weekAgo }.count
        self.daysLogged = Rhythm(meals: meals, workouts: workouts, checkIns: checkIns, today: today, calendar: calendar)
            .daysOfLastSeven(today: today, calendar: calendar)
        self.meals = todaysMeals
        self.workouts = workouts.filter { DayKey($0.date, calendar: calendar) == today }.sorted { $0.date > $1.date }
    }

    /// The next most useful step, which gets Today's one button: the check-in, then the first
    /// meal, then a workout unless it's a recovery day, then meals for the rest of the day.
    var nextStep: Step {
        if checkIn == nil { return .checkIn }
        if calories == 0 { return .meal }
        if workouts.isEmpty && readiness.level != .low { return .workout }
        return .meal
    }

    enum Step { case checkIn, meal, workout }
}
