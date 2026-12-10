import Foundation

/// Calorie and macro targets, and how the day's verdict moves them.
///
/// The twist on fixed targets: fuel follows the day. On a push day there are more carbs to
/// train on; on a recovery day fewer, since less is burned (by percentages the user picks).
/// Protein and fat stay put, because recovery needs protein either way.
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

    /// Fiber: 14 g for every 1,000 kcal, the US dietary guidelines' rule of thumb.
    var fiber: Int { Int((Double(calories) * 14 / 1000).rounded()) }
    /// Sugar: at most 10% of calories (US dietary guidelines' limit for added sugar).
    var sugar: Int { Int((Double(calories) * 0.1 / 4).rounded()) }
    /// Sodium: at most 2,300 mg a day.
    var sodium: Int { 2300 }

    /// Calories the macros add up to (4 per gram of protein and carbs, 9 per gram of fat).
    var macroCalories: Int { protein * 4 + carbs * 4 + fats * 9 }

    /// Today's targets: on a push day `boost` percent more carbs, on a recovery day `cut` fewer.
    func adjusted(for level: Readiness.Level, boost: Int = 20, cut: Int = 15) -> FuelTargets {
        let factor = switch level {
        case .high: 1 + Double(boost) / 100
        case .moderate: 1.0
        case .low: 1 - Double(cut) / 100
        }
        let change = Int((Double(carbs) * factor).rounded()) - carbs
        return FuelTargets(calories: calories + change * 4, protein: protein, carbs: carbs + change, fats: fats)
    }

    /// Today's targets for an account: adjusted to the verdict when the account wants that.
    static func today(goals: User.Goals, level: Readiness.Level) -> FuelTargets {
        let base = FuelTargets(goals: goals)
        return goals.fuelFollowsVerdict ? base.adjusted(for: level, boost: goals.pushCarbBoost, cut: goals.recoveryCarbCut) : base
    }

    /// A day's targets: today follows the verdict, any other day the everyday targets.
    static func on(_ day: DayKey, today: DayKey, goals: User.Goals, level: Readiness.Level) -> FuelTargets {
        day == today ? Self.today(goals: goals, level: level) : FuelTargets(goals: goals)
    }

    /// What the verdict did to today's carbs, in a sentence; nil when nothing changed. With a
    /// check-in Apple Health measured, it starts with the heart number behind the day.
    static func note(goals: User.Goals, level: Readiness.Level, checkIn: CheckIn? = nil) -> String? {
        guard goals.fuelFollowsVerdict else { return nil }
        let change = today(goals: goals, level: level).carbs - FuelTargets(goals: goals).carbs
        let effect: String
        switch level {
        case .high where change > 0:
            effect = "Push day, \(change) g more carbs."
        case .low where change < 0:
            effect = "Recovery day, \(-change) g fewer carbs."
        default:
            return nil
        }
        return [cause(of: level, checkIn), effect].compactMap { $0 }.joined(separator: " ")
    }

    /// The measured reason for a push or recovery day, when the heart numbers point that way.
    private static func cause(of level: Readiness.Level, _ checkIn: CheckIn?) -> String? {
        switch (level, checkIn?.hrvChange, checkIn?.restingHrChange) {
        case (.low, let hrv?, _) where hrv <= -8:
            "HRV \(jsRound(abs(hrv)))% under your usual."
        case (.low, _, let resting?) where resting >= 5:
            "Resting heart rate \(jsRound(resting)) bpm above your usual."
        case (.high, let hrv?, _) where hrv >= 8:
            "HRV \(jsRound(hrv))% above your usual."
        default:
            nil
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
                      carbs: $0.carbs + $1.carbs, fats: $0.fats + $1.fats, fiber: $0.fiber + ($1.fiber ?? 0),
                      sugar: $0.sugar + ($1.sugar ?? 0), sodium: $0.sodium + ($1.sodium ?? 0))
        }
        // The account's meals in order, then any meal name from before a rename, so nothing hides.
        let listed = Meal.Kind.allCases
        let others = todays.map(\.mealType).filter { !listed.contains($0) }
        let kinds = listed + others.reduce(into: [Meal.Kind]()) { if !$0.contains($1) { $0.append($1) } }
        byKind = kinds.map { kind in (kind, todays.filter { $0.mealType == kind }) }
    }

    /// Every food of the day, meal by meal.
    var meals: [Meal] { byKind.flatMap(\.meals) }

    static func == (lhs: FuelDay, rhs: FuelDay) -> Bool {
        lhs.day == rhs.day && lhs.eaten == rhs.eaten && lhs.byKind.map(\.meals) == rhs.byKind.map(\.meals)
    }

    /// Calories and protein for each of the 7 days ending on `day`, oldest first.
    static func week(meals: [Meal], ending day: DayKey, calendar: Calendar = .current) -> [FuelDay] {
        (0..<7).reversed().map { FuelDay(meals: meals, day: day.adding(days: -$0, calendar: calendar), calendar: calendar) }
    }
}

/// What to eat next, in one sentence, from what is left of today's targets. The point of Fuel
/// is that you always know the next step, without reading numbers.
/// One short line for what to eat next: what's still missing today, split across the meals
/// left, the most-lacking first ("Lunch · 60 g protein · 75 g carbs").
enum FuelAdvice {
    /// "Lunch" and the amounts to aim for in it, shown as a label and pills.
    struct Next: Equatable {
        let label: String
        var amounts: [String] = []
    }

    static func next(eaten: Nutrition, targets: FuelTargets, level: Readiness.Level, hour: Int) -> String {
        let parts = parts(eaten: eaten, targets: targets, level: level, hour: hour)
        return ([parts.label] + parts.amounts).joined(separator: ", ")
    }

    static func parts(eaten: Nutrition, targets: FuelTargets, level: Readiness.Level, hour: Int) -> Next {
        let caloriesLeft = targets.calories - Int(eaten.calories.rounded())
        if caloriesLeft < -100 {
            return Next(label: "Over by \((-caloriesLeft).formatted()) kcal, keep it light")
        }
        let mealsLeft: Double = switch hour {
        case ..<11: 3
        case 11..<15: 2
        default: 1
        }
        // (name, left, target, the least worth mentioning for one meal)
        let macros: [(String, Double, Double, Double)] = [
            ("protein", Double(targets.protein) - eaten.protein, Double(targets.protein), 10),
            ("carbs", Double(targets.carbs) - eaten.carbs, Double(targets.carbs), 15),
            ("fat", Double(targets.fats) - eaten.fats, Double(targets.fats), 5),
        ]
        let lacking = macros
            .filter { $0.2 > 0 && $0.1 / $0.2 >= 0.1 && $0.1 / mealsLeft >= $0.3 }
            .sorted { $0.1 / $0.2 > $1.1 / $1.2 }
            .map { "\(roundedToFive($0.1 / mealsLeft)) g \($0.0)" }
        guard !lacking.isEmpty else { return Next(label: "On target for today") }
        let kind = Meal.Kind.forHour(hour)
        let label = hour >= 21 ? "Before bed" : kind == .snack ? "Next meal" : kind.rawValue
        return Next(label: label, amounts: lacking)
    }

    private static func roundedToFive(_ grams: Double) -> Int {
        max(5, Int((grams / 5).rounded()) * 5)
    }
}
