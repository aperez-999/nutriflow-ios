import Foundation

/// How an amount of food is typed when changing it: by weight or volume when its weight is
/// known, otherwise as servings of what was logged. A millilitre counts as a gram, as on labels.
enum FoodAmountUnit: String, CaseIterable, Identifiable {
    case serving = "servings", gram = "g", ounce = "oz", millilitre = "ml", fluidOunce = "fl oz", cup = "cups"
    var id: String { rawValue }

    /// The units for a food whose weight is known.
    static let measured: [FoodAmountUnit] = [.gram, .ounce, .millilitre, .fluidOunce, .cup]

    /// Grams (or millilitres) in one; nil for servings.
    var size: Double? {
        switch self {
        case .serving: nil
        case .gram, .millilitre: 1
        case .ounce: 28.3495
        case .fluidOunce: 29.5735
        case .cup: 240
        }
    }

    /// Ounces in US units, otherwise grams; millilitres or fluid ounces for a drink.
    static func starting(drink: Bool, system: UnitSystem = .current) -> FoodAmountUnit {
        switch system {
        case .us: drink ? .fluidOunce : .ounce
        case .metric: drink ? .millilitre : .gram
        }
    }
}
