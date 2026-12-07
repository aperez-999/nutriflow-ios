import Foundation

/// Where the readiness score comes from, part by part, as short sentences. The logs give up to 100 points (recovery 30, food 40, consistency 30), and a check-in,
/// when there is one, counts for 35% of the score.
struct ReadinessBreakdown: Equatable {
    struct Part: Equatable, Identifiable {
        let title: String
        let points: Int
        let maximum: Int
        let explanation: String

        var id: String { title }
        var fraction: Double { maximum > 0 ? Double(points) / Double(maximum) : 0 }
    }

    let fromLogs: [Part]
    /// How the user feels, from the check-in; nil without one.
    let fromCheckIn: Part?

    var logPoints: Int { fromLogs.reduce(0) { $0 + $1.points } }

    /// How the two halves combine into the score.
    var blend: String {
        fromCheckIn == nil
            ? "No check-in today, so your logs decide the score on their own."
            : "Your logs count for 65% of the score and your check-in for 35%."
    }

    init(readiness: Readiness, checkIn: CheckIn?) {
        let factors = readiness.factors
        fromLogs = [
            Part(title: "Recovery from training", points: factors.recoveryScore, maximum: 30,
                 explanation: Self.recovery(factors)),
            Part(title: "Food", points: factors.nutritionScore, maximum: 40,
                 explanation: Self.food(factors)),
            Part(title: "Consistency", points: factors.activityScore, maximum: 30,
                 explanation: Self.consistency(factors)),
        ]
        if let checkIn, let body = factors.bodyScore {
            fromCheckIn = Part(title: "How you feel", points: body, maximum: 100, explanation: Self.feeling(checkIn))
        } else {
            fromCheckIn = nil
        }
    }

    private static func recovery(_ factors: Readiness.Factors) -> String {
        guard let hours = factors.latestWorkoutHours else { return "No workout in a while, so you're fresh." }
        let last = hours < 24 ? "Last session \(hours) h ago" : "Last session \(Int((Double(hours) / 24).rounded())) days ago"
        switch factors.highLoadCount {
        case 0: return "\(last)."
        case 1: return "\(last), 1 hard one in 3 days."
        default: return "\(last), \(factors.highLoadCount) hard ones in 3 days."
        }
    }

    private static func food(_ factors: Readiness.Factors) -> String {
        let today = switch factors.todayMeals {
        case 0: "Nothing logged today"
        case 1: "1 meal today"
        default: "\(factors.todayMeals) meals today"
        }
        guard factors.averageCalories > 0 else { return "\(today), and nothing in the days before." }
        return "\(today). Lately about \(factors.averageCalories.formatted()) kcal and \(factors.averageProtein) g protein a day."
    }

    private static func consistency(_ factors: Readiness.Factors) -> String {
        let workouts = switch factors.workoutsLast7Days {
        case 0: "No workouts in 7 days"
        case 1: "1 workout in 7 days"
        default: "\(factors.workoutsLast7Days) workouts in 7 days"
        }
        let streak = switch factors.loggingStreak {
        case 0: "Nothing logged in a row yet."
        case 1: "Logged 1 day in a row."
        default: "Logged \(factors.loggingStreak) days in a row."
        }
        return "\(workouts). \(streak)"
    }

    private static func feeling(_ checkIn: CheckIn) -> String {
        // In the words the check-in asked them; older check-ins kept soreness as a number.
        let sore = checkIn.soreAreas.map { $0.isEmpty ? "nothing sore" : "sore " + $0.map(\.rawValue).joined(separator: ", ") }
            ?? "soreness \(checkIn.soreness) of 5"
        let felt = "Slept \(checkIn.sleepHours.fieldText) h, energy \(EnergyChoice(rating: checkIn.energy).spoken), \(sore)."
        let heart = HealthSignals(hrvChange: checkIn.hrvChange, restingHrChange: checkIn.restingHrChange).summary
        return [felt, heart].compactMap { $0 }.joined(separator: " ")
    }
}
