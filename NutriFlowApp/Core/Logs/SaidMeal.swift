import Foundation

/// One food from a sentence ("two eggs, toast and a coffee for breakfast"), to log on its own.
/// A food you've logged before is your own log of it, so your numbers win over a guess; any
/// other food is the estimate's.
struct SaidFood: Identifiable, Equatable {
    let id = UUID()
    let estimate: MealEstimate.Item
    /// Your log of this food, when you've had it.
    let yours: Meal?
    /// The share of the amount below that was eaten; changed with − and +.
    var scale: Double

    var name: String { yours?.foodName ?? estimate.name }
    /// What scale 1 is: your logged amount, or the amount said.
    var baseGrams: Double { yours?.grams ?? estimate.grams }
    var grams: Double { baseGrams * scale }
    var nutrition: Nutrition { (yours?.nutrition ?? estimate.nutrition).scaled(by: scale) }

    /// The same food with the other numbers: the estimate's, or yours.
    func switched(to mine: Meal?) -> SaidFood {
        SaidMeal.food(estimate, yours: mine)
    }

    func newMeal(as kind: Meal.Kind, on day: DayKey) -> NewMeal {
        if let yours {
            var meal = NewMeal(again: yours, as: kind, on: day)
            guard scale != 1 else { return meal }
            let n = nutrition
            (meal.calories, meal.protein, meal.carbs, meal.fats) = (n.calories, n.protein, n.carbs, n.fats)
            meal.fiber = yours.fiber.map { $0 * scale }
            meal.sugar = yours.sugar.map { $0 * scale }
            meal.sodium = yours.sodium.map { $0 * scale }
            meal.grams = yours.grams.map { ($0 * scale * 10).rounded() / 10 }
            meal.portion = yours.portion.map { var p = $0; p.quantity = (p.quantity * scale * 100).rounded() / 100; return p }
            return meal
        }
        let n = nutrition
        return NewMeal(date: day.storedDate(), mealType: kind, foodName: estimate.name, calories: n.calories.rounded(),
                       protein: n.protein, carbs: n.carbs, fats: n.fats,
                       fiber: estimate.fiber.map { $0 * scale }, sugar: estimate.sugar.map { $0 * scale },
                       sodium: estimate.sodium.map { $0 * scale }, grams: (grams * 10).rounded() / 10, unit: "g")
    }
}

enum SaidMeal {
    /// Each item of the estimate, as your own food where you have one.
    static func foods(from estimate: MealEstimate, yours: [Meal]) -> [SaidFood] {
        estimate.items.map { food($0, yours: match(for: $0.name, in: yours)) }
    }

    /// Your food at your usual amount. When the sentence said a clearly different amount
    /// ("two eggs" where you log one), the amount said, in quarters.
    static func food(_ item: MealEstimate.Item, yours: Meal?) -> SaidFood {
        guard let yours else { return SaidFood(estimate: item, yours: nil, scale: 1) }
        var scale = 1.0
        if let grams = yours.grams, grams > 0 {
            let ratio = item.grams / grams
            if abs(ratio - 1) > 0.3 { scale = min(max((ratio * 4).rounded() / 4, 0.25), 4) }
        }
        return SaidFood(estimate: item, yours: yours, scale: scale)
    }

    /// The food of yours this is: every word of the shorter name in the longer one ("Eggs" is
    /// "Scrambled eggs"), the most logged first, as `yours` is ordered.
    static func match(for name: String, in yours: [Meal]) -> Meal? {
        let said = words(name)
        guard !said.isEmpty else { return nil }
        return yours.first { meal in
            let mine = words(meal.foodName)
            guard !mine.isEmpty else { return false }
            let (short, long) = mine.count <= said.count ? (mine, said) : (said, mine)
            return short.allSatisfy(long.contains)
        }
    }

    /// The meal named in the sentence ("for lunch", "at dinner", "snack"), if one is.
    static func kind(in text: String, kinds: [Meal.Kind]) -> Meal.Kind? {
        let said = Set(words(text))
        return kinds.first { kind in
            let name = words(kind.rawValue)
            return !name.isEmpty && name.allSatisfy(said.contains)
        }
    }

    /// Lower case, no accents, plurals as one ("eggs" is "egg", "berries" is "berry").
    static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map { word in
                var word = String(word)
                if word.count > 4, word.hasSuffix("ies") { word = String(word.dropLast(3)) + "y" }
                else if word.count > 3, word.hasSuffix("s"), !word.hasSuffix("ss") { word.removeLast() }
                return word
            }
    }
}
