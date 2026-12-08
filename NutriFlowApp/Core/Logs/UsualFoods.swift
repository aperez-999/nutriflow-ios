import Foundation

/// The foods someone logs again and again, so they can log them again in one tap.
/// Ranked by how often they were logged, then how recently. They come from the logs on the
/// account, so they're the same on every device.
enum UsualFoods {
    /// The last different foods logged, newest first.
    static func recent(_ meals: [Meal], limit: Int = 8) -> [Meal] {
        var seen = Set<String>()
        return meals.sorted { $0.date > $1.date }.filter { meal in
            let key = meal.foodName.trimmingCharacters(in: .whitespaces).lowercased()
            return !key.isEmpty && seen.insert(key).inserted
        }
        .prefix(limit)
        .map { $0 }
    }

    static func from(_ meals: [Meal], limit: Int = 6) -> [Meal] {
        var groups: [String: (count: Int, latest: Meal)] = [:]
        for meal in meals {
            let key = meal.foodName.trimmingCharacters(in: .whitespaces).lowercased()
            guard !key.isEmpty else { continue }
            if let group = groups[key] {
                groups[key] = (group.count + 1, meal.date > group.latest.date ? meal : group.latest)
            } else {
                groups[key] = (1, meal)
            }
        }
        return groups.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.latest.date > $1.latest.date }
            .prefix(limit)
            .map(\.latest)
    }
}

extension NewMeal {
    /// The same food again, today.
    init(again meal: Meal, as kind: Meal.Kind, on day: DayKey) {
        self.init(date: day.storedDate(), mealType: kind, foodName: meal.foodName, calories: meal.calories,
                  protein: meal.protein, carbs: meal.carbs, fats: meal.fats,
                  fiber: meal.fiber, sugar: meal.sugar, sodium: meal.sodium, grams: meal.grams, unit: meal.unit, portion: meal.portion)
    }
}
