import Foundation

/// "Does this fit today?": what a food would do to today's numbers, in plain words.
/// It describes the day, never the food: nothing is good or bad, only more or less of a goal.
struct FoodFit: Equatable {
    let caloriesBefore: Double
    let caloriesAfter: Double
    let calorieGoal: Double
    let proteinBefore: Double
    let proteinAfter: Double
    let proteinGoal: Double
    let headline: String
    /// At most three short sentences.
    let notes: [String]

    /// `targets` are today's (see `FuelTargets.today`), so a push day leaves room for more.
    init(adding food: Nutrition, to summary: DaySummary, targets: FuelTargets) {
        caloriesBefore = summary.calories
        caloriesAfter = summary.calories + food.calories
        calorieGoal = Double(targets.calories)
        proteinBefore = summary.protein
        proteinAfter = summary.protein + food.protein
        proteinGoal = Double(targets.protein)

        let fits = caloriesAfter <= calorieGoal
        headline = fits ? "Fits today." : "Goes past today’s calories."

        var notes: [String] = []
        let proteinShare = Self.percent(proteinAfter, of: proteinGoal)
        // Protein-dense: 20 g or more, or at least 30% of its calories from protein.
        let proteinDense = food.protein >= 20 || (food.calories > 0 && food.protein * 4 / food.calories >= 0.3)
        notes.append(proteinDense
            ? "A strong protein hit: \(Int(food.protein.rounded())) g, taking you to \(proteinShare)% of today’s protein."
            : "Takes you to \(proteinShare)% of today’s protein.")

        let left = Int((calorieGoal - caloriesAfter).rounded())
        notes.append(fits
            ? "Leaves \(left.formatted()) kcal for the rest of today."
            : "\((-left).formatted()) kcal past your \(Int(calorieGoal).formatted()) kcal goal.")

        if !summary.workouts.isEmpty, food.protein >= 15 {
            notes.append("Well timed after today’s session.")
        } else if summary.workouts.isEmpty, summary.readiness.level == .high, food.carbs >= 20 {
            notes.append("Carbs to fuel a hard session today.")
        }
        self.notes = notes
    }

    var calorieFractions: (before: Double, after: Double) {
        (Self.fraction(caloriesBefore, of: calorieGoal), Self.fraction(caloriesAfter, of: calorieGoal))
    }

    var proteinFractions: (before: Double, after: Double) {
        (Self.fraction(proteinBefore, of: proteinGoal), Self.fraction(proteinAfter, of: proteinGoal))
    }

    private static func percent(_ value: Double, of goal: Double) -> Int {
        goal > 0 ? Int((value / goal * 100).rounded()) : 0
    }

    private static func fraction(_ value: Double, of goal: Double) -> Double {
        goal > 0 ? min(value / goal, 1) : 0
    }
}
