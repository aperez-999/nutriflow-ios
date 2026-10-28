import Foundation

/// Suggested daily targets from height, weight, age and sex (the Mifflin-St Jeor equation),
/// how often the person trains, and what they're training for. A starting point, said
/// plainly, that the person can take or leave.
struct TargetSuggestion: Equatable {
    let calories: Int
    let protein: Int
    /// "About 1,750 kcal at rest, ×1.55 for 4 sessions a week, +10% to build muscle."
    let explanation: String

    /// Nil until height, weight and birth year are all known.
    init?(body: User.Body, goals: User.Goals, about: User.About, year: Int = Calendar.current.component(.year, from: .now)) {
        guard let height = body.heightCm, let weight = body.weightKg, let birthYear = body.birthYear else { return nil }
        let age = Double(year - birthYear)
        // Mifflin-St Jeor: +5 for men, −161 for women; the midpoint when not given.
        let sexTerm: Double = switch body.sex {
        case .male: 5
        case .female: -161
        case nil: -78
        }
        let resting = 10 * weight + 6.25 * height - 5 * age + sexTerm

        let (activity, activityWords): (Double, String) = switch goals.weeklyWorkouts {
        case 0: (1.2, "no training")
        case 1...2: (1.375, "\(goals.weeklyWorkouts) session\(goals.weeklyWorkouts == 1 ? "" : "s") a week")
        case 3...5: (1.55, "\(goals.weeklyWorkouts) sessions a week")
        default: (1.725, "\(goals.weeklyWorkouts) sessions a week")
        }

        let (adjustment, goalWords, proteinPerKg): (Double, String?, Double) = switch about.goal {
        case "Lose fat": (0.8, "−20% to lose fat", 2.0)
        case "Build muscle": (1.1, "+10% to build muscle", 1.8)
        case "Get stronger": (1.05, "+5% to get stronger", 1.8)
        case "Train for an event": (1, nil, 1.6)
        default: (1, nil, 1.4)
        }

        let raw = resting * activity * adjustment
        calories = min(max(Int((raw / 50).rounded()) * 50, 1200), 6000)
        protein = min(max(Int((weight * proteinPerKg / 5).rounded()) * 5, 20), 400)

        let restText = "About \(Int((resting / 10).rounded() * 10).formatted()) kcal at rest"
        let activityText = "×\(activity.formatted(.number.precision(.fractionLength(0...3)))) for \(activityWords)"
        explanation = ([restText, activityText] + [goalWords].compactMap { $0 }).joined(separator: ", ")
            + ". Protein: \(proteinPerKg.formatted(.number.precision(.fractionLength(1)))) g per kg."
    }
}
