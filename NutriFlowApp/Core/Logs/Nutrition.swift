import Foundation

/// Calories and macros for some amount of food.
struct Nutrition: Codable, Equatable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fats: Double
    /// Grams; 0 when the food's data doesn't say.
    var fiber: Double = 0
    /// Grams; 0 when unknown.
    var sugar: Double = 0
    /// Milligrams; 0 when unknown.
    var sodium: Double = 0

    static let zero = Nutrition(calories: 0, protein: 0, carbs: 0, fats: 0)

    func scaled(by factor: Double) -> Nutrition {
        Nutrition(calories: calories * factor, protein: protein * factor, carbs: carbs * factor, fats: fats * factor,
                  fiber: fiber * factor, sugar: sugar * factor, sodium: sodium * factor)
    }

    static func + (a: Nutrition, b: Nutrition) -> Nutrition {
        Nutrition(calories: a.calories + b.calories, protein: a.protein + b.protein, carbs: a.carbs + b.carbs,
                  fats: a.fats + b.fats, fiber: a.fiber + b.fiber, sugar: a.sugar + b.sugar, sodium: a.sodium + b.sodium)
    }
}

// Fiber is optional in every source (and older entries don't have it).
extension Nutrition {
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        calories = try container.decode(Double.self, forKey: .calories)
        protein = try container.decodeIfPresent(Double.self, forKey: .protein) ?? 0
        carbs = try container.decodeIfPresent(Double.self, forKey: .carbs) ?? 0
        fats = try container.decodeIfPresent(Double.self, forKey: .fats) ?? 0
        fiber = try container.decodeIfPresent(Double.self, forKey: .fiber) ?? 0
        sugar = try container.decodeIfPresent(Double.self, forKey: .sugar) ?? 0
        sodium = try container.decodeIfPresent(Double.self, forKey: .sodium) ?? 0
    }
}

/// A way to measure a food: its label serving, a household measure ("cup, cooked"), or a
/// weight or volume. `size` is how many grams (millilitres for drinks) one of it is.
struct PortionUnit: Hashable, Identifiable {
    enum Kind: String, Hashable, Codable { case serving, measure, gram, ounce, millilitre, fluidOunce }

    let kind: Kind
    /// "1 container (150 g)" for a serving, "cup, cooked" for a measure, "g", "oz", ...
    let name: String
    /// Nil for a serving whose label doesn't give its weight.
    let size: Double?

    var id: String { "\(kind)-\(name)" }

    static let gram = PortionUnit(kind: .gram, name: "g", size: 1)
    static let ounce = PortionUnit(kind: .ounce, name: "oz", size: 28.3495)
    static let millilitre = PortionUnit(kind: .millilitre, name: "ml", size: 1)
    static let fluidOunce = PortionUnit(kind: .fluidOunce, name: "fl oz", size: 29.5735)
    static let cup = PortionUnit(kind: .measure, name: "cup", size: 240)

    var isWeightOrVolume: Bool { [.gram, .ounce, .millilitre, .fluidOunce].contains(kind) }

    /// What one tap of + or − adds.
    var step: Double {
        switch kind {
        case .gram, .millilitre: 10
        case .ounce, .fluidOunce, .serving, .measure: 0.5
        }
    }

    var range: ClosedRange<Double> {
        switch kind {
        case .gram, .millilitre: 1...2000
        case .ounce, .fluidOunce: 0.25...70
        case .serving, .measure: 0.25...20
        }
    }

    /// How it reads in the unit menu: "Servings: 2 Tbsp (32 g)", "cup, cooked (158 g)", "Grams".
    var menuTitle: String {
        switch kind {
        case .serving: "Servings: \(name)"
        case .measure: size.map { "\(name) (\($0.fieldText) g)" } ?? name
        case .gram: "Grams"
        case .ounce: "Ounces"
        case .millilitre: "Millilitres"
        case .fluidOunce: "Fluid ounces"
        }
    }

    /// "1 serving", "2 servings", "1.5 cups, cooked", "2 bananas", "150 g", "4 oz".
    func describe(_ quantity: Double) -> String {
        let count = quantity.fieldText
        switch kind {
        case .serving: return quantity == 1 ? "1 serving" : "\(count) servings"
        case .measure: return "\(count) \(quantity == 1 ? name : Self.plural(name))"
        default: return "\(count) \(name)"
        }
    }

    /// "cup, cooked" → "cups, cooked"; "medium slice" → "medium slices": the noun before any comma.
    static func plural(_ name: String) -> String {
        let parts = name.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false)
        let noun = String(parts[0])
        let rest = parts.count > 1 ? "," + parts[1] : ""
        // Sizes and "whole" describe the food; they don't take an s.
        let unchanged: Set<String> = ["whole", "small", "medium", "large", "nfs"]
        guard let last = noun.split(separator: " ").last, !last.hasSuffix("s"), last.first?.isLetter == true,
              !unchanged.contains(last.lowercased()) else { return name }
        let plural = last.hasSuffix("ch") || last.hasSuffix("sh") || last.hasSuffix("x") ? last + "es" : last + "s"
        return noun.dropLast(last.count) + plural + rest
    }
}

/// How much of a food was eaten: a quantity of a unit.
struct Portion: Hashable {
    var unit: PortionUnit
    var quantity: Double

    var description: String { unit.describe(quantity) }

    /// The same amount of food in another unit, rounded to that unit's steps; one of it when
    /// either unit has no known weight.
    func converted(to unit: PortionUnit) -> Portion {
        guard let from = self.unit.size, let to = unit.size else { return Portion(unit: unit, quantity: 1) }
        let quantity = (self.quantity * from / to / unit.step).rounded() * unit.step
        return Portion(unit: unit, quantity: unit.range.clamped(quantity))
    }
}

/// Grams and ounces, or millilitres and fluid ounces: which comes first, and the default amount.
enum UnitSystem: String, CaseIterable, Identifiable {
    case metric = "Metric"
    case us = "US"

    static let storageKey = "units"

    var id: String { rawValue }

    /// The choice in Settings, or the phone's region until there is one.
    static var current: UnitSystem {
        UserDefaults.standard.string(forKey: storageKey).flatMap(UnitSystem.init(rawValue:))
            ?? (Locale.current.measurementSystem == .us ? .us : .metric)
    }
}

/// What is known about a food's size: nutrition per 100 g or ml, its label serving, and
/// household measures ("1 cup, cooked = 158 g").
struct FoodPortions: Equatable {
    struct Serving: Codable, Equatable {
        /// As the label says it, e.g. "1 container (150 g)".
        let label: String
        /// In `unit`, when known.
        let amount: Double?
        let nutrition: Nutrition
    }

    struct Measure: Decodable, Equatable {
        /// "cup, cooked": what one of it is called.
        let label: String
        let grams: Double
    }

    /// "g" or "ml".
    let unit: String
    let per100: Nutrition?
    let serving: Serving?
    var measures: [Measure] = []

    private var isDrink: Bool { unit == "ml" }

    /// Every way this food can be measured: its serving, its household measures, then weight
    /// (or volume) in the system the user uses first.
    func units(for system: UnitSystem = .current) -> [PortionUnit] {
        var units: [PortionUnit] = []
        if let piece = labelPiece, piece.count < 1 {
            // "1/2 bagel (57 g)": a whole one first, since that's what people eat.
            units.append(piece.unit)
        }
        if let serving {
            units.append(PortionUnit(kind: .serving, name: serving.label, size: serving.amount))
        }
        if let piece = labelPiece, piece.count > 1 {
            // "2 slices (56 g)": one slice too.
            units.append(piece.unit)
        }
        guard per100 != nil || serving?.amount != nil else { return units }
        if per100 != nil {
            units += measures.map { PortionUnit(kind: .measure, name: $0.label, size: $0.grams) }
        }
        // Weight and volume both, the food's own kind first (a millilitre counts as a gram, as
        // labels do); drinks also by the cup.
        let weight: [PortionUnit] = system == .us ? [.ounce, .gram] : [.gram, .ounce]
        let volume: [PortionUnit] = system == .us ? [.fluidOunce, .millilitre] : [.millilitre, .fluidOunce]
        return units + (isDrink ? volume + [.cup] + weight : weight + volume)
    }

    /// The piece a label serving counts ("1/2 bagel (57 g)", "2 slices (56 g)"), and how many of
    /// it the serving is; nil when the label names no piece or doesn't weigh it.
    var labelPiece: (unit: PortionUnit, count: Double)? {
        guard let serving, let amount = serving.amount, amount > 0,
              let match = serving.label.firstMatch(of: /^\s*(\d+\s*\/\s*\d+|½|¼|¾|\d*\.\d+|\d+)\s+([A-Za-z][A-Za-z -]*?)\s*\(/)
        else { return nil }
        let raw = String(match.1).replacingOccurrences(of: " ", with: "")
        let count: Double? = switch raw {
        case "½": 0.5
        case "¼": 0.25
        case "¾": 0.75
        default:
            Self.fraction(raw)
        }
        let noun = String(match.2).trimmingCharacters(in: .whitespaces).lowercased()
        // "1 serving" and "1 portion" are the serving itself, not a piece of it.
        guard let count, count > 0, count != 1, !["serving", "servings", "portion", "portions"].contains(noun) else { return nil }
        let singular = count > 1 && noun.hasSuffix("s") && !noun.hasSuffix("ss") ? String(noun.dropLast()) : noun
        return (PortionUnit(kind: .measure, name: singular, size: amount / count), count)
    }

    /// "1/2" → 0.5, "3" → 3; nil for anything else.
    private static func fraction(_ text: String) -> Double? {
        let parts = text.split(separator: "/").compactMap { Double($0) }
        switch parts.count {
        case 1 where !text.contains("/"): return parts[0]
        case 2 where parts[1] > 0: return parts[0] / parts[1]
        default: return nil
        }
    }

    /// Whether the label gives a serving at all; without one the amount is a guess to check.
    var hasLabelServing: Bool { serving != nil || !measures.isEmpty }

    /// One serving, else one of its first household measure, else 100 g (4 oz in US units).
    func defaultPortion(for system: UnitSystem = .current) -> Portion {
        let units = units(for: system)
        if let first = units.first, first.kind == .serving || first.kind == .measure {
            return Portion(unit: first, quantity: 1)
        }
        switch (system, isDrink) {
        case (.us, false): return Portion(unit: .ounce, quantity: 4)
        case (.us, true): return Portion(unit: .fluidOunce, quantity: 8)
        case (.metric, false): return Portion(unit: .gram, quantity: 100)
        case (.metric, true): return Portion(unit: .millilitre, quantity: 250)
        }
    }

    func nutrition(for portion: Portion) -> Nutrition {
        // A serving is the package's own line ("1 bar, 210 kcal"), as printed: per 100 g
        // figures worked back from a label round differently (208).
        if portion.unit.kind == .serving, let serving {
            return serving.nutrition.scaled(by: portion.quantity)
        }
        guard let size = portion.unit.size else {
            // A serving the label doesn't weigh: its own numbers, times how many.
            return (serving?.nutrition ?? .zero).scaled(by: portion.quantity)
        }
        let amount = portion.quantity * size
        if let per100 { return per100.scaled(by: amount / 100) }
        guard let serving, let servingSize = serving.amount, servingSize > 0 else { return .zero }
        return serving.nutrition.scaled(by: amount / servingSize)
    }

    /// "= 237 g" under a portion that isn't already in grams or millilitres.
    func equivalent(of portion: Portion) -> String? {
        guard let size = portion.unit.size, portion.unit.kind != .gram, portion.unit.kind != .millilitre else { return nil }
        return "= \((portion.quantity * size).rounded().fieldText) \(unit)"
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
