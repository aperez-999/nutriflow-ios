import Foundation

/// A few foods logged together under one name ("My usual breakfast"), saved on the account.
/// Logging one adds a single entry with the totals, and lists the foods in its notes.
struct SavedMeal: Codable, Equatable, Identifiable {
    struct Item: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        var calories: Double
        var protein: Double
        var carbs: Double
        var fats: Double
        var fiber: Double?
        var sugar: Double?
        var sodium: Double?

        enum CodingKeys: String, CodingKey { case name, calories, protein, carbs, fats, fiber, sugar, sodium }

        var nutrition: Nutrition {
            Nutrition(calories: calories, protein: protein, carbs: carbs, fats: fats,
                      fiber: fiber ?? 0, sugar: sugar ?? 0, sodium: sodium ?? 0)
        }
    }

    /// The server's id; a new meal has none until it is saved.
    var id: String
    var name: String
    var items: [Item]
    /// A batch: what the whole pot weighed cooked, in grams. Its foods go in raw, as they were
    /// weighed into the pot, and a share is logged by the weight of the plate.
    var cookedGrams: Double?

    /// The limits the API keeps to.
    static let maxMeals = 30
    static let maxItems = 15

    init(id: String = UUID().uuidString, name: String, items: [Item], cookedGrams: Double? = nil) {
        self.id = id
        self.name = name
        self.items = items
        self.cookedGrams = cookedGrams
    }

    /// A batch measured by weight: the totals spread over the cooked weight. Nil for a meal
    /// that's logged whole.
    var batchPortions: FoodPortions? {
        guard let cookedGrams, cookedGrams > 0 else { return nil }
        return FoodPortions(unit: "g", per100: total.scaled(by: 100 / cookedGrams), serving: nil)
    }

    var total: Nutrition {
        items.reduce(.zero) {
            Nutrition(calories: $0.calories + $1.calories, protein: $0.protein + $1.protein, carbs: $0.carbs + $1.carbs,
                      fats: $0.fats + $1.fats, fiber: $0.fiber + ($1.fiber ?? 0), sugar: $0.sugar + ($1.sugar ?? 0),
                      sodium: $0.sodium + ($1.sodium ?? 0))
        }
    }

    /// "3 foods · 540 kcal"
    var summary: String {
        if let cookedGrams {
            return "Batch, \(Int(cookedGrams.rounded()).formatted()) g cooked, \(Int(total.calories.rounded()).formatted()) kcal"
        }
        return "\(items.count) \(items.count == 1 ? "food" : "foods"), \(Int(total.calories.rounded()).formatted()) kcal"
    }
}

extension SavedMeal.Item {
    /// A food as the meal form would log it.
    init(_ meal: NewMeal) {
        self.init(name: meal.foodName, calories: meal.calories, protein: meal.protein, carbs: meal.carbs,
                  fats: meal.fats, fiber: meal.fiber, sugar: meal.sugar, sodium: meal.sodium)
    }

    /// A food already in the diary.
    init(_ meal: Meal) {
        self.init(name: meal.foodName, calories: meal.calories, protein: meal.protein, carbs: meal.carbs,
                  fats: meal.fats, fiber: meal.fiber, sugar: meal.sugar, sodium: meal.sodium)
    }
}

extension NewMeal {
    /// A saved meal as one entry: its name, the totals, and its foods in the notes.
    init(saved: SavedMeal, as kind: Meal.Kind, on day: DayKey) {
        let total = saved.total
        self.init(date: day.storedDate(), mealType: kind, foodName: saved.name,
                  calories: total.calories.rounded(), protein: (total.protein * 10).rounded() / 10,
                  carbs: (total.carbs * 10).rounded() / 10, fats: (total.fats * 10).rounded() / 10)
        setExtras(from: total)
        notes = saved.items.map(\.name).joined(separator: ", ")
    }
}
