import Foundation

/// A logged food's amount, read back so it can be changed the way it was entered: in the measure
/// it was picked in, or by weight when its weight is known. Editing a food and logging it again
/// from Recent both start here.
extension Meal {
    /// What it weighed, in grams (or ml), when that was kept.
    var loggedGrams: Double? { (grams ?? 0) > 0 ? grams : nil }

    /// Whether anything says how much it was.
    var hasAmount: Bool { portion != nil || loggedGrams != nil }

    /// The amount as entered: the portion picked, else its weight in the user's units, else
    /// one serving of what was logged.
    var startingPortion: Portion {
        portion?.portion ?? Self.startingPortion(grams: loggedGrams, drink: unit == "ml", system: .current)
    }

    /// The food measured as logged, with `start` standing for exactly what was logged.
    var loggedPortions: FoodPortions {
        portions(grams: loggedGrams, unit: unit ?? "g", from: startingPortion)
    }

    /// The food measured from `start`, weighing `grams` (or ml, when `unit` is "ml"): the measure
    /// it was picked in, and by weight when that's known.
    func portions(grams: Double?, unit: String, from start: Portion) -> FoodPortions {
        let per100 = grams.map { nutrition.scaled(by: 100 / $0) }
        let one = start.quantity > 0 ? nutrition.scaled(by: 1 / start.quantity) : nutrition
        let picked = start.unit
        switch picked.kind {
        case .measure where picked.size != nil && per100 != nil:
            return FoodPortions(unit: unit, per100: per100, serving: nil,
                                measures: [.init(label: picked.name, grams: picked.size!)])
        case .serving, .measure:
            return FoodPortions(unit: unit, per100: per100,
                                serving: .init(label: picked.name, amount: picked.size, nutrition: one))
        default:
            // Entered by weight or volume: those units only.
            return FoodPortions(unit: unit, per100: per100, serving: nil)
        }
    }

    /// A weight in the user's first unit, rounded to read well; one serving when it isn't known.
    static func startingPortion(grams: Double?, drink: Bool, system: UnitSystem) -> Portion {
        guard let grams else {
            return Portion(unit: PortionUnit(kind: .serving, name: "as logged", size: nil), quantity: 1)
        }
        let unit: PortionUnit = switch (system, drink) {
        case (.us, false): .ounce
        case (.us, true): .fluidOunce
        case (.metric, false): .gram
        case (.metric, true): .millilitre
        }
        let exact = grams / (unit.size ?? 1)
        let rounded = unit.kind == .gram || unit.kind == .millilitre ? exact.rounded() : (exact * 10).rounded() / 10
        return Portion(unit: unit, quantity: max(rounded, unit.range.lowerBound))
    }
}
