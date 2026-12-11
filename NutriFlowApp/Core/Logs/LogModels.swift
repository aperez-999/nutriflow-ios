import Foundation

/// A logged meal (the backend calls it a diet entry).
struct Meal: Codable, Identifiable, Equatable {
    /// One of the day's meals. The usual four, unless the account renamed them or added more
    /// (up to six, in Me → Meals); the list is kept on this phone from the account.
    struct Kind: Hashable, Codable, Identifiable {
        let rawValue: String

        init(_ name: String) { rawValue = name }

        init(from decoder: any Decoder) throws {
            rawValue = try decoder.singleValueContainer().decode(String.self)
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }

        var id: String { rawValue }

        static let breakfast = Kind("Breakfast")
        static let lunch = Kind("Lunch")
        static let dinner = Kind("Dinner")
        static let snack = Kind("Snack")
        static let defaults = [breakfast, lunch, dinner, snack]
        static let storageKey = "meals.names"

        /// This account's meals, in order.
        static var allCases: [Kind] {
            UserDefaults.standard.stringArray(forKey: storageKey).map { $0.map(Kind.init) } ?? defaults
        }

        /// The meal that fits the time of day, as on the website: the usual one if the account
        /// has it, otherwise the meal in the same place in the day.
        static func forHour(_ hour: Int) -> Kind {
            let usual: Kind = switch hour {
            case ..<11: .breakfast
            case 11..<15: .lunch
            case 17..<21: .dinner
            default: .snack
            }
            let meals = allCases
            if meals.contains(usual) { return usual }
            let position = defaults.firstIndex(of: usual) ?? 0
            return meals[min(position, meals.count - 1)]
        }
    }

    let id: String
    var date: Date
    var mealType: Kind
    var foodName: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fats: Double
    var notes: String?
    /// Grams, when the food said.
    var fiber: Double?
    var sugar: Double?
    /// Milligrams.
    var sodium: Double?
    /// How much was eaten, when known: grams, or millilitres when `unit` is "ml".
    var grams: Double?
    var unit: String?
    /// The amount as it was picked ("1.5 cups, cooked"), when it was picked from a food.
    var portion: LoggedPortion?
    /// When it was logged. `date` is the day it's for (stored at noon), so this is what puts a
    /// day's foods in the order they went in. Nil until the server has it.
    var createdAt: Date?

    enum CodingKeys: String, CodingKey {
        case id = "_id", date, mealType, foodName, calories, protein, carbs, fats, notes, fiber, sugar, sodium, grams, unit, portion, createdAt
    }

    /// How much it was, under its name in the diary: "130 g", "1 bottle · 340 ml",
    /// "1.5 cups, cooked · 237 g", "2 servings". A food logged before amounts were kept, or
    /// added without one, is one serving of what was logged.
    var amountText: String {
        let weight = weightText
        guard let portion else { return weight ?? "1 serving" }
        let unit = portion.portion.unit
        // Picked by weight or volume: the weight says it all.
        if unit.isWeightOrVolume { return portion.portion.description }
        var picked = portion.portion.description
        if unit.kind == .serving {
            // "1 container (150 g)" → "1 container"; more than one reads as servings.
            let name = unit.name.replacing(/\s*\(.*\)\s*$/, with: "")
            picked = portion.quantity == 1 && !name.isEmpty ? name : picked
        }
        // "1 bottle (340 ml)": what was picked, and what it weighs.
        return weight.map { "\(picked) (\($0))" } ?? picked
    }

    /// "130 g", "340 ml", or "4.6 oz" in US units; nil without a weight.
    private var weightText: String? {
        guard let grams, grams > 0 else { return nil }
        let drink = unit == "ml"
        if UnitSystem.current == .us {
            let ounces = (grams / (drink ? PortionUnit.fluidOunce.size! : PortionUnit.ounce.size!) * 10).rounded() / 10
            return "\(ounces.fieldText) \(drink ? "fl oz" : "oz")"
        }
        return "\(grams.rounded().fieldText) \(drink ? "ml" : "g")"
    }

    var nutrition: Nutrition {
        Nutrition(calories: calories, protein: protein, carbs: carbs, fats: fats,
                  fiber: fiber ?? 0, sugar: sugar ?? 0, sodium: sodium ?? 0)
    }

    /// "22 g protein · 40 g carbs · 9 g fat", leaving out what is zero.
    var macroLine: String {
        let parts = [(protein, "protein"), (carbs, "carbs"), (fats, "fat")]
            .filter { $0.0.rounded() > 0 }
            .map { "\($0.0.rounded().fieldText)\u{00A0}g \($0.1)" }
        return parts.isEmpty ? "No macros logged" : parts.joined(separator: ", ")
    }
}

/// A correction to a logged workout: only what changed is sent.
struct WorkoutChange: Encodable, Equatable {
    var workoutName: String?
    var type: Workout.Kind?
    var duration: Double?
    var caloriesBurned: Double?
    var intensity: Workout.Intensity?
    var activity: String?
    var speedKmh: Double?
    var inclinePercent: Double?
    var exercises: [Workout.Exercise]?
    var calorieSource: Workout.CalorieSource?
    /// Set when it no longer goes by speed (a treadmill edited into a bike ride).
    var clearsSpeed = false

    var isEmpty: Bool { self == WorkoutChange() }

    private enum CodingKeys: String, CodingKey {
        case workoutName, type, duration, caloriesBurned, intensity, activity, speedKmh, inclinePercent
        case exercises, calorieSource
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(workoutName, forKey: .workoutName)
        try container.encodeIfPresent(type, forKey: .type)
        try container.encodeIfPresent(duration, forKey: .duration)
        try container.encodeIfPresent(caloriesBurned, forKey: .caloriesBurned)
        try container.encodeIfPresent(intensity, forKey: .intensity)
        try container.encodeIfPresent(activity, forKey: .activity)
        try container.encodeIfPresent(exercises, forKey: .exercises)
        try container.encodeIfPresent(calorieSource, forKey: .calorieSource)
        if clearsSpeed {
            try container.encodeNil(forKey: .speedKmh)
            try container.encodeNil(forKey: .inclinePercent)
        } else {
            try container.encodeIfPresent(speedKmh, forKey: .speedKmh)
            try container.encodeIfPresent(inclinePercent, forKey: .inclinePercent)
        }
    }

    /// The workout with this change, as the server will have it.
    func applied(to workout: Workout) -> Workout {
        var workout = workout
        if let workoutName { workout.workoutName = workoutName }
        if let type { workout.type = type }
        if let duration { workout.duration = duration }
        if let caloriesBurned { workout.caloriesBurned = caloriesBurned }
        if let intensity { workout.intensity = intensity }
        if let activity { workout.activity = activity }
        if let exercises { workout.exercises = exercises }
        if let calorieSource { workout.calorieSource = calorieSource }
        if clearsSpeed {
            workout.speedKmh = nil
            workout.inclinePercent = nil
        } else {
            if let speedKmh { workout.speedKmh = speedKmh }
            if let inclinePercent { workout.inclinePercent = inclinePercent }
        }
        return workout
    }
}

/// A correction to a logged meal: only what changed is sent.
struct MealChange: Encodable, Equatable {
    var mealType: Meal.Kind?
    var foodName: String?
    var calories: Double?
    var protein: Double?
    var carbs: Double?
    var fats: Double?
    var fiber: Double?
    var sugar: Double?
    var sodium: Double?
    var grams: Double?
    var unit: String?
    var portion: LoggedPortion?

    /// The meal with this change, as the server will have it.
    func applied(to meal: Meal) -> Meal {
        var meal = meal
        if let mealType { meal.mealType = mealType }
        if let foodName { meal.foodName = foodName }
        if let calories { meal.calories = calories }
        if let protein { meal.protein = protein }
        if let carbs { meal.carbs = carbs }
        if let fats { meal.fats = fats }
        if let fiber { meal.fiber = fiber }
        if let sugar { meal.sugar = sugar }
        if let sodium { meal.sodium = sodium }
        if let grams { meal.grams = grams; meal.unit = unit ?? meal.unit }
        if let portion { meal.portion = portion }
        return meal
    }
}

/// What the app sends to log a meal.
struct NewMeal: Codable, Equatable {
    var date: Date
    var mealType: Meal.Kind
    var foodName: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fats: Double
    /// Grams (sodium in milligrams), when known; left out otherwise.
    var fiber: Double?
    var sugar: Double?
    var sodium: Double?
    /// What was in it, for a saved meal; left out otherwise.
    var notes: String?
    /// How much was eaten, when the food's weight is known: grams, or millilitres ("ml").
    var grams: Double?
    var unit: String?
    var portion: LoggedPortion?

    /// The amount as picked, and its weight when the food's size is known.
    mutating func setAmount(_ portion: Portion, of portions: FoodPortions) {
        self.portion = LoggedPortion(portion)
        guard let size = portion.unit.size else { return }
        grams = ((portion.quantity * size) * 10).rounded() / 10
        unit = portions.unit
    }

    /// The extras from a food's numbers, rounded, leaving out what isn't known.
    mutating func setExtras(from nutrition: Nutrition) {
        fiber = nutrition.fiber > 0 ? (nutrition.fiber * 10).rounded() / 10 : nil
        sugar = nutrition.sugar > 0 ? (nutrition.sugar * 10).rounded() / 10 : nil
        sodium = nutrition.sodium > 0 ? nutrition.sodium.rounded() : nil
    }
}

struct Workout: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case strength = "Strength", cardio = "Cardio", flexibility = "Flexibility", sports = "Sports", other = "Other"
        var id: String { rawValue }
    }

    enum Intensity: String, Codable, CaseIterable, Identifiable {
        case low = "Low", medium = "Medium", high = "High"
        var id: String { rawValue }

        /// How people say it about a workout.
        var effort: String {
            switch self { case .low: "Light"; case .medium: "Moderate"; case .high: "Hard" }
        }
    }

    let id: String
    var date: Date
    var type: Kind
    var workoutName: String?
    /// Minutes.
    var duration: Double
    var caloriesBurned: Double
    var intensity: Intensity?
    /// Set when the workout came from Apple Health.
    var externalId: String?
    /// What it was, when picked from a list: a lifting day ("Push") or a machine ("Treadmill").
    var activity: String?
    var speedKmh: Double?
    var inclinePercent: Double?
    /// What was done, exercise by exercise; nil for a quick log.
    var exercises: [Exercise]?
    /// Where `caloriesBurned` came from; nil for older logs.
    var calorieSource: CalorieSource?

    /// One exercise of a session and its sets.
    struct Exercise: Codable, Equatable, Hashable, Identifiable {
        var name: String
        /// The exercise library's id, when it came from there.
        var slug: String?
        var sets: [Set]

        var id: String { slug ?? name.lowercased() }

        /// One set: a weight and reps, reps alone for bodyweight, or seconds for a hold.
        struct Set: Codable, Equatable, Hashable {
            var weightKg: Double?
            var reps: Double?
            var seconds: Double?

            var isEmpty: Bool { (reps ?? 0) == 0 && (seconds ?? 0) == 0 }
        }
    }

    enum CalorieSource: String, Codable {
        case watch, estimate, manual
    }

    var isFromHealth: Bool { externalId?.hasPrefix("apple-health:") == true }

    /// "5.5 km/h · 12%" for a walk or run by speed, else "Hard".
    func pace(us: Bool = UnitSystem.current == .us) -> String? {
        guard let speedKmh, speedKmh > 0 else { return intensity?.effort }
        let speed = us ? "\((((speedKmh / 1.609344) * 10).rounded() / 10).fieldText) mph" : "\(speedKmh.fieldText) km/h"
        guard let inclinePercent, inclinePercent > 0 else { return speed }
        return "\(speed), \(inclinePercent.fieldText)%"
    }

    /// "45 min · Hard", or "30 min · 5.5 km/h · 12%".
    func detail(us: Bool = UnitSystem.current == .us) -> String {
        (["\(Int(duration.rounded())) min"] + [pace(us: us)].compactMap { $0 }).joined(separator: ", ")
    }

    /// The name to show: the exercise, or the kind of session when it has none.
    var title: String {
        let name = workoutName?.trimmingCharacters(in: .whitespaces) ?? ""
        return name.isEmpty ? "\(type.rawValue) session" : name
    }

    enum CodingKeys: String, CodingKey {
        case id = "_id", date, type, workoutName, duration, caloriesBurned, intensity, externalId
        case activity, speedKmh, inclinePercent, exercises, calorieSource
    }
}

/// What the app sends to log a workout.
struct NewWorkout: Codable, Equatable {
    var date: Date
    var type: Workout.Kind
    var workoutName: String
    var duration: Double
    var caloriesBurned: Double
    var intensity: Workout.Intensity
    /// Where it was recorded, so importing it again doesn't log it twice.
    var externalId: String?
    var activity: String?
    var speedKmh: Double?
    var inclinePercent: Double?
    var exercises: [Workout.Exercise]?
    var calorieSource: Workout.CalorieSource?
}

/// The morning check-in: one per day.
struct CheckIn: Codable, Equatable {
    var dayKey: DayKey
    /// Hours, in half-hour steps.
    var sleepHours: Double
    /// 1 (drained) to 5 (charged).
    var energy: Int
    /// 1 (none) to 5 (very sore).
    var soreness: Int
    var waterCups: Int
    /// Measured by Apple Health: HRV against the 30-day average (percent) and resting heart
    /// rate against its average (beats per minute). Nil for a check-in typed by hand.
    var hrvChange: Double?
    var restingHrChange: Double?
    /// Where it's sore today (empty is nowhere); nil on check-ins made before it was asked.
    var soreAreas: [BodyArea]?
    /// Minutes there are to train today; 0 is a rest day. Nil when not said.
    var minutesAvailable: Int?

    /// What the sleep slider covers.
    static let sleepRange = 3.0...12.0

    static func starting(on day: DayKey) -> CheckIn {
        CheckIn(dayKey: day, sleepHours: 7, energy: 3, soreness: 1, waterCups: 4, soreAreas: [], minutesAvailable: 45)
    }

    /// The fields the API takes; the day goes in the URL.
    struct Body: Encodable {
        let sleepHours: Double
        let energy: Int
        let soreness: Int
        let waterCups: Int
        let hrvChange: Double?
        let restingHrChange: Double?
        let soreAreas: [BodyArea]?
        let minutesAvailable: Int?
    }

    var body: Body {
        Body(sleepHours: sleepHours, energy: energy, soreness: soreness, waterCups: waterCups,
             hrvChange: hrvChange, restingHrChange: restingHrChange,
             soreAreas: soreAreas, minutesAvailable: minutesAvailable)
    }
}

/// The amount of a food as it was picked: how many of which measure. Kept with the meal, so
/// the diary shows "1.5 cups, cooked" and editing starts from the same measure.
struct LoggedPortion: Codable, Equatable {
    var quantity: Double
    var kind: PortionUnit.Kind
    var name: String
    /// Grams (or ml) in one; nil for a serving the label doesn't weigh.
    var size: Double?

    init(_ portion: Portion) {
        quantity = (portion.quantity * 100).rounded() / 100
        kind = portion.unit.kind
        name = portion.unit.name
        size = portion.unit.size
    }

    var portion: Portion {
        Portion(unit: PortionUnit(kind: kind, name: name, size: size), quantity: quantity)
    }
}
