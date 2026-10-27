import Foundation

/// Calories and macros for some amount of food.
struct Nutrition: Codable, Equatable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fats: Double

    static let zero = Nutrition(calories: 0, protein: 0, carbs: 0, fats: 0)

    func scaled(by factor: Double) -> Nutrition {
        Nutrition(calories: calories * factor, protein: protein * factor, carbs: carbs * factor, fats: fats * factor)
    }
}

/// How much of a food was eaten: a number of servings, or grams (millilitres for drinks).
struct Portion: Equatable {
    enum Mode: Equatable { case servings, amount }

    var mode: Mode
    var servings = 1.0
    var amount = 100.0
}

/// What is known about a food's size: nutrition per 100 g or ml, per serving, or both.
struct FoodPortions: Equatable {
    struct Serving: Decodable, Equatable {
        /// As the label says it, e.g. "1 container (150 g)".
        let label: String
        /// In `unit`, when known.
        let amount: Double?
        let nutrition: Nutrition
    }

    /// "g" or "ml".
    let unit: String
    let per100: Nutrition?
    let serving: Serving?

    /// One serving when the label has one, otherwise 100 g.
    var defaultPortion: Portion {
        serving != nil ? Portion(mode: .servings) : Portion(mode: .amount)
    }

    /// Whether the amount can be set in grams (needs nutrition per 100 g).
    var allowsAmount: Bool { per100 != nil }

    func nutrition(for portion: Portion) -> Nutrition {
        switch portion.mode {
        case .servings:
            if let serving { return serving.nutrition.scaled(by: portion.servings) }
            return (per100 ?? .zero).scaled(by: portion.servings)
        case .amount:
            if let per100 { return per100.scaled(by: portion.amount / 100) }
            guard let serving, let size = serving.amount, size > 0 else { return .zero }
            return serving.nutrition.scaled(by: portion.amount / size)
        }
    }

    /// "1 serving", "1.5 servings" or "150 g".
    func describe(_ portion: Portion) -> String {
        switch portion.mode {
        case .servings:
            let count = portion.servings.fieldText
            return portion.servings == 1 ? "1 serving" : "\(count) servings"
        case .amount:
            return "\(portion.amount.fieldText) \(unit)"
        }
    }

    /// USDA and Open Food Facts write grams and millilitres several ways.
    static func unit(from raw: String?) -> String {
        switch raw?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "ml", "mlt", "l": "ml"
        default: "g"
        }
    }
}

extension Double {
    /// A field's text for a number: no trailing ".0", at most one decimal.
    var fieldText: String {
        let rounded = (self * 10).rounded() / 10
        return rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
    }
}
