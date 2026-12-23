import Foundation

/// The foods someone logs again and again, so they can log them again in one tap.
/// Ranked by how often they were logged, then how recently. They come from the logs on the
/// account, so they're the same on every device.
enum UsualFoods {
    /// The last different foods logged, newest first: by day, then by when each went in. One
    /// still on its way to the server went in just now.
    static func recent(_ meals: [Meal], limit: Int = 20) -> [Meal] {
        var seen = Set<String>()
        return meals.sorted {
            let (a, b) = (DayKey($0.date), DayKey($1.date))
            return a != b ? a > b : ($0.createdAt ?? .distantFuture) > ($1.createdAt ?? .distantFuture)
        }
        .filter { meal in
            let key = meal.foodName.trimmingCharacters(in: .whitespaces).lowercased()
            return !key.isEmpty && seen.insert(key).inserted
        }
        .prefix(limit)
        .map { $0 }
    }

    /// Foods of yours whose name has every word searched, at the start of one of its words
    /// ("chick br" finds "Chicken breast"). `foods` are in the order to show them.
    static func matching(_ query: String, in foods: [Meal], limit: Int = 3) -> [Meal] {
        let wanted = words(query)
        guard !wanted.isEmpty else { return [] }
        return Array(foods.lazy.filter { meal in
            let name = words(meal.foodName)
            return wanted.allSatisfy { word in name.contains { $0.hasPrefix(word) } }
        }.prefix(limit))
    }

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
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

    /// The same food again, at `scale` times the amount logged last time.
    init(again meal: Meal, scale: Double, as kind: Meal.Kind, on day: DayKey) {
        self.init(again: meal, as: kind, on: day)
        guard scale != 1 else { return }
        let n = meal.nutrition.scaled(by: scale)
        (calories, protein, carbs, fats) = (n.calories, n.protein, n.carbs, n.fats)
        fiber = meal.fiber.map { $0 * scale }
        sugar = meal.sugar.map { $0 * scale }
        sodium = meal.sodium.map { $0 * scale }
        grams = meal.grams.map { ($0 * scale * 10).rounded() / 10 }
        portion = meal.portion.map { var p = $0; p.quantity = (p.quantity * scale * 100).rounded() / 100; return p }
    }
}
