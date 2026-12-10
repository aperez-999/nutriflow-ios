import Foundation

/// Everything Today shows, computed from the logs: the website's `dashboardUtils.js`.
struct DaySummary: Equatable {
    /// Today's plan for each flow: a headline that fits on one line, and the website's fuller advice.
    struct Plan: Equatable {
        struct Advice: Equatable {
            let headline: String
            let detail: String
        }

        let workoutIntensity: String
        let train: Advice
        let fuel: Advice
        let recover: Advice
    }

    let day: DayKey
    let readiness: Readiness
    let checkIn: CheckIn?
    let calories: Double
    let protein: Double
    /// Sessions in the last 7 days (rolling, not calendar week).
    let weeklyWorkouts: Int
    /// Days in a row with anything logged. One missed day is forgiven; two in a row end it.
    let streak: Int
    let plan: Plan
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
        self.streak = Rhythm(meals: meals, workouts: workouts, checkIns: checkIns, today: today, calendar: calendar).current
        self.plan = Self.plan(readiness: readiness, calories: calories, calorieGoal: Double(goals.dailyCalories))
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

    static func plan(readiness: Readiness, calories: Double, calorieGoal: Double) -> Plan {
        let score = readiness.score
        let factors = readiness.factors

        typealias Advice = Plan.Advice

        var intensity = "Moderate"
        var train = Advice(headline: "Quality reps, a little in reserve",
                           detail: "Stop each set a rep or two short of failure.")
        if score >= 75 {
            intensity = "High"
            train = Advice(headline: "Go hard on your main lifts",
                           detail: "Push the big lifts or intervals. Stop when form slips.")
        } else if score < 45 {
            intensity = "Low"
            train = Advice(headline: "Light movement only",
                           detail: "A walk, mobility or an easy spin.")
        }

        var fuel = Advice(headline: "Regular meals",
                          detail: "Protein and carbs at each one.")
        if factors.todayMeals == 0 {
            fuel = Advice(headline: "Eat before you train",
                          detail: "Something with protein and carbs, an hour or two before.")
        } else if factors.averageProtein > 0, factors.averageProtein < 90 {
            fuel = Advice(headline: "25 to 35 g of protein next meal",
                          detail: "Your protein has been low lately.")
        } else if calorieGoal > 0, calories < calorieGoal * 0.7 {
            fuel = Advice(headline: "Make the next meal a full one",
                          detail: "You’re well under your calories so far.")
        } else if factors.averageCalories > 0, factors.averageCalories < 1600 {
            fuel = Advice(headline: "A full meal, not another snack",
                          detail: "You’ve been eating light the last few days.")
        }

        var recover = Advice(headline: "Water and a normal bedtime",
                             detail: "A short walk after training helps too.")
        if score < 45 {
            recover = Advice(headline: "Easy day, early night",
                             detail: "Move a little, drink more, sleep a bit earlier.")
        } else if factors.workoutsLast7Days >= 5 {
            recover = Advice(headline: "Cool down, sleep well",
                             detail: "Five or more sessions this week. Give sleep priority.")
        } else if score >= 75 {
            recover = Advice(headline: "Cool down and drink after",
                             detail: "So tomorrow feels as good as today.")
        }

        return Plan(workoutIntensity: intensity, train: train, fuel: fuel, recover: recover)
    }
}
