import Foundation

/// What a food would do to today's numbers: the calories and protein before and after, and
/// what's left. About the day's targets, never the food being good or bad.
struct FoodFit: Equatable {
    let caloriesBefore: Double
    let caloriesAfter: Double
    let calorieGoal: Double
    let proteinBefore: Double
    let proteinAfter: Double
    let proteinGoal: Double
    let headline: String
    /// One plain line: what's left after it, or how far past the goal it goes.
    let notes: [String]

    init(adding food: Nutrition, to summary: DaySummary, targets: FuelTargets) {
        caloriesBefore = summary.calories
        caloriesAfter = summary.calories + food.calories
        calorieGoal = Double(targets.calories)
        proteinBefore = summary.protein
        proteinAfter = summary.protein + food.protein
        proteinGoal = Double(targets.protein)

        let fits = caloriesAfter <= calorieGoal
        headline = fits ? "Fits today" : "Goes past today’s calories"

        let left = Int((calorieGoal - caloriesAfter).rounded())
        notes = [fits
            ? "Leaves \(left.formatted()) kcal for the rest of today."
            : "\((-left).formatted()) kcal past your \(Int(calorieGoal).formatted()) kcal goal."]
    }

    var calorieFractions: (before: Double, after: Double) {
        (Self.fraction(caloriesBefore, of: calorieGoal), Self.fraction(caloriesAfter, of: calorieGoal))
    }

    var proteinFractions: (before: Double, after: Double) {
        (Self.fraction(proteinBefore, of: proteinGoal), Self.fraction(proteinAfter, of: proteinGoal))
    }

    private static func fraction(_ value: Double, of goal: Double) -> Double {
        goal > 0 ? min(value / goal, 1) : 0
    }
}
