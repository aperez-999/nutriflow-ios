import Foundation

/// Calorie and macro targets, and how the day's verdict moves them.
///
/// The twist on fixed targets: fuel follows the day. On a push day there are more carbs to
/// train on; on a recovery day fewer, since less is burned. Protein and fat stay put, because
/// recovery needs protein either way.
struct FuelTargets: Equatable {
    var calories: Int
    var protein: Int
    var carbs: Int
    var fats: Int

    /// When there's no fat target, fat is 30% of calories, and carbs are whatever is left.
    static let defaultFatShare = 0.3

    init(calories: Int, protein: Int, carbs: Int, fats: Int) {
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fats = fats
    }

    /// The everyday targets from the account's goals.
    init(goals: User.Goals) {
        let fats = goals.dailyFats ?? Int((Double(goals.dailyCalories) * Self.defaultFatShare / 9).rounded())
        let carbs = goals.dailyCarbs
            ?? max(0, Int((Double(goals.dailyCalories - goals.dailyProtein * 4 - fats * 9) / 4).rounded()))
        self.init(calories: goals.dailyCalories, protein: goals.dailyProtein, carbs: carbs, fats: fats)
    }

    /// Calories the macros add up to (4 per gram of protein and carbs, 9 per gram of fat).
    var macroCalories: Int { protein * 4 + carbs * 4 + fats * 9 }

    /// Today's targets: on a push day 20% more carbs, on a recovery day 15% fewer.
    func adjusted(for level: Readiness.Level) -> FuelTargets {
        let factor = switch level {
        case .high: 1.2
        case .moderate: 1.0
        case .low: 0.85
        }
        let change = Int((Double(carbs) * factor).rounded()) - carbs
        return FuelTargets(calories: calories + change * 4, protein: protein, carbs: carbs + change, fats: fats)
    }

    /// Today's targets for an account: adjusted to the verdict when the account wants that.
    static func today(goals: User.Goals, level: Readiness.Level) -> FuelTargets {
        let base = FuelTargets(goals: goals)
        return goals.fuelFollowsVerdict ? base.adjusted(for: level) : base
    }

    /// What the verdict did to today's carbs, in a sentence; nil when nothing changed.
    static func note(goals: User.Goals, level: Readiness.Level) -> String? {
        guard goals.fuelFollowsVerdict else { return nil }
        let change = FuelTargets(goals: goals).adjusted(for: level).carbs - FuelTargets(goals: goals).carbs
        switch level {
        case .high where change > 0:
            return "Push day: \(change) g more carbs to train on. Protein and fat stay the same."
        case .low where change < 0:
            return "Recovery day: \(-change) g fewer carbs. Protein stays the same to help you recover."
        default:
            return nil
        }
    }
}

/// A preset split of calories between protein, carbs and fat.
enum MacroSplit: String, CaseIterable, Identifiable {
    case balanced = "Balanced"
    case highProtein = "High protein"
    case lowerCarb = "Lower carb"
    case endurance = "Endurance"

    var id: String { rawValue }

    /// Shares of calories: protein, carbs, fat.
    var shares: (protein: Double, carbs: Double, fats: Double) {
        switch self {
        case .balanced: (0.3, 0.4, 0.3)
        case .highProtein: (0.4, 0.3, 0.3)
        case .lowerCarb: (0.35, 0.25, 0.4)
        case .endurance: (0.2, 0.55, 0.25)
        }
    }

    var detail: String {
        let shares = shares
        let percent = { (share: Double) in Int((share * 100).rounded()) }
        return "\(percent(shares.protein))% protein, \(percent(shares.carbs))% carbs, \(percent(shares.fats))% fat"
    }

    func targets(calories: Int) -> FuelTargets {
        let kcal = Double(calories)
        return FuelTargets(
            calories: calories,
            protein: Int((kcal * shares.protein / 4).rounded()),
            carbs: Int((kcal * shares.carbs / 4).rounded()),
            fats: Int((kcal * shares.fats / 9).rounded())
        )
    }
}

/// What was eaten on one day: totals, and the meals grouped by kind.
struct FuelDay: Equatable {
    let day: DayKey
    let eaten: Nutrition
    /// Breakfast, lunch, dinner, snack, in that order, each with its meals (oldest first).
    let byKind: [(kind: Meal.Kind, meals: [Meal])]

    init(meals: [Meal], day: DayKey, calendar: Calendar = .current) {
        let todays = meals.filter { DayKey($0.date, calendar: calendar) == day }.sorted { $0.date < $1.date }
        self.day = day
        eaten = todays.reduce(.zero) {
            Nutrition(calories: $0.calories + $1.calories, protein: $0.protein + $1.protein,
                      carbs: $0.carbs + $1.carbs, fats: $0.fats + $1.fats)
        }
        byKind = Meal.Kind.allCases.map { kind in (kind, todays.filter { $0.mealType == kind }) }
    }

    static func == (lhs: FuelDay, rhs: FuelDay) -> Bool {
        lhs.day == rhs.day && lhs.eaten == rhs.eaten && lhs.byKind.map(\.meals) == rhs.byKind.map(\.meals)
    }

    /// Calories and protein for each of the 7 days ending on `day`, oldest first.
    static func week(meals: [Meal], ending day: DayKey, calendar: Calendar = .current) -> [FuelDay] {
        (0..<7).reversed().map { FuelDay(meals: meals, day: day.adding(days: -$0, calendar: calendar), calendar: calendar) }
    }
}
