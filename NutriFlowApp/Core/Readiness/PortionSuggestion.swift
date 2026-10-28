import Foundation

/// "Fits your day": how much of a food suits what is left of today. It sizes the food for the
/// meal it is part of, not the whole day: what is left is shared over the meals still to come.
/// A protein-rich food gets enough to cover this meal's share of the protein still needed,
/// within the meal's calories; anything else is sized as a side, a third of the meal.
enum PortionSuggestion {
    /// Meals still to come today, counting the one being logged.
    static func mealsLeft(hour: Int) -> Int {
        switch hour {
        case ..<11: 3
        case 11..<15: 2
        default: 1
        }
    }

    /// Nil when there is nothing left to fit (or the food has no calories to size it by).
    static func suggest(_ portions: FoodPortions, in unit: PortionUnit, left: Nutrition, hour: Int) -> Portion? {
        guard left.calories >= 100 else { return nil }
        let one = portions.nutrition(for: Portion(unit: unit, quantity: 1))
        guard one.calories > 0 else { return nil }

        let meals = Double(mealsLeft(hour: hour))
        let mealCalories = left.calories / meals
        let proteinRich = one.protein * 4 / one.calories >= 0.2
        let quantity = proteinRich && left.protein > 5
            ? min(left.protein / meals / one.protein, mealCalories / one.calories)
            : mealCalories / 3 / one.calories

        let stepped = max((quantity / unit.step).rounded() * unit.step, unit.step)
        return Portion(unit: unit, quantity: unit.range.clamped(stepped))
    }
}
