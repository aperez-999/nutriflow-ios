import Foundation

/// The daily readiness score: a Swift port of the website's `shared/readinessScore.js`.
/// It must give the same answer for the same logs, which `ReadinessParityTests` checks
/// against fixtures produced by the JavaScript. Change both together.
struct Readiness: Equatable {
    enum Level: String, Codable {
        case high, moderate, low

        /// The daily verdict.
        var verdict: String {
            switch self {
            case .high: "Push day"
            case .moderate: "Steady day"
            case .low: "Recovery day"
            }
        }
    }

    struct Factors: Equatable, Codable {
        var recoveryScore: Int
        var nutritionScore: Int
        var activityScore: Int
        var latestWorkoutHours: Int?
        var workoutsLast7Days: Int
        var workoutsLast3Days: Int
        var highLoadCount: Int
        var todayMeals: Int
        var todayCalories: Double
        var averageCalories: Int
        var averageProtein: Int
        var loggingStreak: Int
        var bodyScore: Int?
    }

    let score: Int
    let level: Level
    let shortRecommendation: String
    let recommendations: [String]
    let factors: Factors
}

extension Readiness {
    /// 0 to 100 from a check-in: sleep matters most, then energy, soreness and water; a
    /// measured heart signal, when there is one, moves the result a little.
    static func bodyScore(_ checkIn: CheckIn?) -> Int? {
        guard let checkIn else { return nil }
        let hours = checkIn.sleepHours
        let sleep: Double = switch hours {
        case 7...9: 1
        case let h where h > 9: 0.85
        case 6..<7: 0.75
        case 5..<6: 0.5
        default: 0.2
        }
        let energy = (clamp(Double(checkIn.energy), 1, 5) - 1) / 4
        let soreness = (5 - clamp(Double(checkIn.soreness), 1, 5)) / 4
        let water = clamp(Double(checkIn.waterCups) / 8, 0, 1)
        let felt = jsRound(sleep * 40 + energy * 30 + soreness * 20 + water * 10)
        return clamp(felt + heartAdjustment(checkIn), 0, 100)
    }

    /// HRV well under the person's usual or a raised resting heart rate lowers the body score;
    /// HRV above usual raises it a little.
    private static func heartAdjustment(_ checkIn: CheckIn) -> Int {
        var adjustment = 0
        if let hrv = checkIn.hrvChange {
            if hrv <= -15 { adjustment -= 10 } else if hrv <= -8 { adjustment -= 5 } else if hrv >= 8 { adjustment += 4 }
        }
        if let resting = checkIn.restingHrChange, resting >= 5 {
            adjustment -= 5
        }
        return adjustment
    }

    init(meals: [Meal], workouts: [Workout], checkIn: CheckIn?, now: Date = .now, calendar: Calendar = .current) {
        let days = DayMath(now: now, calendar: calendar)
        let sortedWorkouts = workouts.sorted { $0.date > $1.date }
        let sortedMeals = meals.sorted { $0.date > $1.date }

        // Training load.
        let workouts7d = sortedWorkouts.filter { days.daysAgo($0.date) < 7 }
        let workouts3d = sortedWorkouts.filter { days.daysAgo($0.date) < 3 }
        let latestWorkout = sortedWorkouts.first
        let highLoadCount = workouts3d.filter { $0.intensity == .high || $0.duration >= 75 }.count

        // Nutrition by day, in the order the days first appear (as JavaScript's Map keeps them).
        var dayOrder: [DayKey] = []
        var nutrition: [DayKey: (calories: Double, protein: Double, meals: Int)] = [:]
        for meal in sortedMeals {
            let key = DayKey(meal.date, calendar: calendar)
            if nutrition[key] == nil { dayOrder.append(key) }
            let current = nutrition[key] ?? (0, 0, 0)
            nutrition[key] = (current.calories + meal.calories, current.protein + meal.protein, current.meals + 1)
        }
        let today = nutrition[DayKey(now, calendar: calendar)] ?? (0, 0, 0)
        let loggingStreak = Self.loggingStreak(meals: sortedMeals, workouts: sortedWorkouts, days: days)

        let recentDays = dayOrder
            .filter { days.daysAgo($0.startDate(calendar: calendar)) < 3 }
            .compactMap { nutrition[$0] }
        let averageCalories = recentDays.isEmpty ? 0 : jsRound(recentDays.reduce(0) { $0 + $1.calories } / Double(recentDays.count))
        let averageProtein = recentDays.isEmpty ? 0 : jsRound(recentDays.reduce(0) { $0 + $1.protein } / Double(recentDays.count))

        let latestWorkoutHours = latestWorkout.map { now.timeIntervalSince($0.date) / 3600 }

        // Recovery: 0 to 30.
        var recoveryScore = latestWorkout == nil ? 18 : 0
        if let hours = latestWorkoutHours {
            recoveryScore = switch hours {
            case ..<12: 6
            case 12..<24: 11
            case 24..<48: 17
            case 48..<72: 22
            default: 20
            }
        }
        let recentSessions: Int = switch workouts3d.count {
        case 0: 2
        case 1: 5
        case 2: 2
        default: -3
        }
        recoveryScore += recentSessions - highLoadCount * 4
        recoveryScore = clamp(recoveryScore, 0, 30)

        // Nutrition: 0 to 40.
        var nutritionScore: Int = switch today.meals {
        case 3...: 16
        case 2: 13
        case 1: 9
        default: 4
        }
        let calorieScore: Int = switch averageCalories {
        case 1800...2800: 14
        case 1500...: 10
        case 1...: 6
        default: 5
        }
        let proteinScore: Int = switch averageProtein {
        case 110...: 10
        case 80...: 8
        case 1...: 5
        default: 3
        }
        nutritionScore = clamp(nutritionScore + calorieScore + proteinScore, 0, 40)

        // Activity: 0 to 30.
        var activityScore: Int = switch workouts7d.count {
        case 2...5: 18
        case 1, 6: 14
        case 7...: 10
        default: 9
        }
        let streakScore: Int = switch loggingStreak {
        case 5...: 12
        case 3...: 9
        case 1...: 6
        default: 2
        }
        activityScore = clamp(activityScore + streakScore, 0, 30)

        // A same-day check-in blends how the body feels with what the logs imply.
        let logScore = recoveryScore + nutritionScore + activityScore
        let bodyScore = Self.bodyScore(checkIn)
        let blended = bodyScore.map { Double(logScore) * 0.65 + Double($0) * 0.35 } ?? Double(logScore)
        let score = clamp(jsRound(blended), 0, 100)
        let level: Level = score >= 75 ? .high : score >= 45 ? .moderate : .low

        let bundle = Self.recommendationBundle(
            score: score,
            level: level,
            todayMeals: today.meals,
            averageCalories: averageCalories,
            averageProtein: averageProtein,
            latestWorkoutHours: latestWorkoutHours,
            highLoadCount: highLoadCount,
            workouts7d: workouts7d.count,
            loggingStreak: loggingStreak
        )
        let recommendations = Array((Self.checkInRecommendations(checkIn) + bundle.recommendations).prefix(3))

        self.init(
            score: score,
            level: level,
            shortRecommendation: recommendations.first ?? bundle.short,
            recommendations: recommendations,
            factors: Factors(
                recoveryScore: recoveryScore,
                nutritionScore: nutritionScore,
                activityScore: activityScore,
                latestWorkoutHours: latestWorkoutHours.map(jsRound),
                workoutsLast7Days: workouts7d.count,
                workoutsLast3Days: workouts3d.count,
                highLoadCount: highLoadCount,
                todayMeals: today.meals,
                todayCalories: today.calories,
                averageCalories: averageCalories,
                averageProtein: averageProtein,
                loggingStreak: loggingStreak,
                bodyScore: bodyScore
            )
        )
    }

    /// Days in a row with a meal or workout logged, counting back from today (at most 30).
    private static func loggingStreak(meals: [Meal], workouts: [Workout], days: DayMath) -> Int {
        let logged = Set(meals.map { DayKey($0.date, calendar: days.calendar) } + workouts.map { DayKey($0.date, calendar: days.calendar) })
        var streak = 0
        var cursor = DayKey(days.now, calendar: days.calendar)
        while streak < 30, logged.contains(cursor) {
            streak += 1
            cursor = cursor.adding(days: -1, calendar: days.calendar)
        }
        return streak
    }

    private static func checkInRecommendations(_ checkIn: CheckIn?) -> [String] {
        guard let checkIn else { return [] }
        var notes: [String] = []
        if let hrv = checkIn.hrvChange, hrv <= -15 {
            notes.append("Your HRV is \(jsRound(abs(hrv)))% under your usual, a sign your body is still recovering. Keep today easy.")
        }
        if let resting = checkIn.restingHrChange, resting >= 5 {
            notes.append("Your resting heart rate is \(jsRound(resting)) beats above your usual. That often comes before feeling run down, so go lighter.")
        }
        if checkIn.sleepHours < 6 {
            notes.append("Sleep ran short last night, so keep intensity moderate and aim for an earlier night.")
        }
        if checkIn.soreness >= 4 {
            notes.append("Soreness is high today. Favor mobility or train a different muscle group.")
        }
        if checkIn.energy <= 2 {
            notes.append("Energy is low. A walk and a solid meal may do more for you than a hard session.")
        }
        return notes
    }

    private static func recommendationBundle(
        score: Int,
        level: Level,
        todayMeals: Int,
        averageCalories: Int,
        averageProtein: Int,
        latestWorkoutHours: Double?,
        highLoadCount: Int,
        workouts7d: Int,
        loggingStreak: Int
    ) -> (short: String, recommendations: [String]) {
        var notes: [String] = []
        if score >= 75 {
            notes.append("You look ready for a normal or challenging session today.")
        } else if score >= 45 {
            notes.append("A moderate workout makes sense today, especially if you fuel before training.")
        } else {
            notes.append("Lean toward recovery work or a lighter session unless your energy feels better later.")
        }

        if todayMeals == 0 {
            notes.append("Log a meal or snack before training so you are not going in under-fueled.")
        } else if averageCalories > 0, averageCalories < 1600 {
            notes.append("Your recent calorie intake is on the low side, so prioritize eating enough today.")
        }
        if averageProtein > 0, averageProtein < 90 {
            notes.append("Add a higher-protein meal to support recovery and training quality.")
        }
        if let hours = latestWorkoutHours, hours < 24, highLoadCount > 0 {
            notes.append("Because you trained hard recently, keep intensity in check if you still feel sore.")
        }
        if workouts7d == 0 {
            notes.append("A short session is a good way to rebuild momentum if you want to train today.")
        }
        if loggingStreak <= 1 {
            notes.append("Consistent logging will make this score more accurate over time.")
        }

        let short = notes.first ?? (level == .high
            ? "You are in a strong position to train today."
            : "Use today’s logs and energy levels to guide session intensity.")
        return (short, Array(notes.prefix(3)))
    }
}

/// Day arithmetic in the user's calendar, matching the JavaScript's local-time math.
struct DayMath {
    let now: Date
    let calendar: Calendar

    /// Whole days between the start of `date`'s day and the start of today; never negative.
    func daysAgo(_ date: Date) -> Int {
        let diff = calendar.startOfDay(for: now).timeIntervalSince(calendar.startOfDay(for: date))
        return max(0, jsRound(diff / 86_400))
    }
}

/// JavaScript's `Math.round`: halves round up, toward positive infinity.
func jsRound(_ value: Double) -> Int {
    Int((value + 0.5).rounded(.down))
}

func clamp<T: Comparable>(_ value: T, _ low: T, _ high: T) -> T {
    min(max(value, low), high)
}
