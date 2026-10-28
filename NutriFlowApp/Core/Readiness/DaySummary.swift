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
        self.streak = Self.rhythmStreak(meals: meals, workouts: workouts, checkIns: checkIns, today: today, calendar: calendar)
        self.plan = Self.plan(readiness: readiness, calories: calories, calorieGoal: Double(goals.dailyCalories))
        self.meals = todaysMeals
        self.workouts = workouts.filter { DayKey($0.date, calendar: calendar) == today }.sorted { $0.date > $1.date }
    }

    /// The next most useful step, which gets the primary button.
    var nextStep: Step {
        if checkIn == nil { return .checkIn }
        return calories == 0 ? .meal : .workout
    }

    enum Step { case checkIn, meal, workout }

    static func rhythmStreak(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], today: DayKey, calendar: Calendar) -> Int {
        let active = Set(meals.map { DayKey($0.date, calendar: calendar) })
            .union(workouts.map { DayKey($0.date, calendar: calendar) })
            .union(checkIns.map(\.dayKey))
        // Today doesn't break the streak until it is over.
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

    static func plan(readiness: Readiness, calories: Double, calorieGoal: Double) -> Plan {
        let score = readiness.score
        let factors = readiness.factors

        typealias Advice = Plan.Advice

        var intensity = "Moderate"
        var train = Advice(headline: "Quality reps, a little in reserve",
                           detail: "Keep today focused on quality reps, steady pacing, and leaving a little in reserve.")
        if score >= 75 {
            intensity = "High"
            train = Advice(headline: "Go after your main lifts or intervals",
                           detail: "A harder session is a good fit today. Push your main lifts or intervals, then stop before form slips.")
        } else if score < 45 {
            intensity = "Low"
            train = Advice(headline: "Light movement only",
                           detail: "Use today for light movement, mobility, or an easy walk so recovery keeps moving forward.")
        }

        var fuel = Advice(headline: "Balanced meals, enough of them",
                          detail: "Keep meals balanced today with protein, carbs, and enough total intake to support training quality.")
        if factors.todayMeals == 0 {
            fuel = Advice(headline: "Eat before you train",
                          detail: "Eat before your main session today. A simple meal with protein and carbs will improve energy and output.")
        } else if factors.averageProtein > 0, factors.averageProtein < 90 {
            fuel = Advice(headline: "25 to 35 g of protein next meal",
                          detail: "Anchor your next meal around 25-35g of protein to support recovery and make the day more productive.")
        } else if calorieGoal > 0, calories < calorieGoal * 0.7 {
            fuel = Advice(headline: "Make the next meal a full one",
                          detail: "You are still light on calories today, so use the next meal to close the gap with a more substantial option.")
        } else if factors.averageCalories > 0, factors.averageCalories < 1600 {
            fuel = Advice(headline: "A full meal, not another snack",
                          detail: "Recent intake looks low, so prioritize a more complete meal instead of another light snack.")
        }

        var recover = Advice(headline: "Water, a walk, a steady bedtime",
                             detail: "Protect recovery with hydration, a short walk after training, and a consistent bedtime tonight.")
        if score < 45 {
            recover = Advice(headline: "Easy day, extra fluids, early night",
                             detail: "Bias toward recovery today: easy movement, extra fluids, and a slightly earlier night will pay off quickly.")
        } else if factors.workoutsLast7Days >= 5 {
            recover = Advice(headline: "Cooldown and sleep come first",
                             detail: "You have logged a solid week of work, so add cooldown time and keep sleep non-negotiable tonight.")
        } else if score >= 75 {
            recover = Advice(headline: "Cool down and drink after training",
                             detail: "You have room to train well today, but keep the cooldown and post-workout hydration in place so tomorrow stays strong.")
        }

        return Plan(workoutIntensity: intensity, train: train, fuel: fuel, recover: recover)
    }
}
