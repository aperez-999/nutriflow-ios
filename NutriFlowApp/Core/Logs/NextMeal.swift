import Foundation

/// When a session usually happens, asked once on Today and kept on this phone. Logs carry the
/// day but not the hour, so this is the only way to know what comes before training.
enum SessionTime: String, CaseIterable, Identifiable {
    case morning = "Morning"
    case midday = "Midday"
    case evening = "Evening"
    case varies = "It varies"

    static let storageKey = "trainingTime"

    var id: String { rawValue }

    /// The hours a session usually starts in; nil when it varies.
    var hours: Range<Int>? {
        switch self {
        case .morning: 5..<10
        case .midday: 11..<15
        case .evening: 16..<21
        case .varies: nil
        }
    }
}

/// What to eat next, picked from what you've eaten before: a plate you've had (the foods of
/// one meal on one day), or one of your foods, for the next meal not logged yet. It fits the
/// calories and protein left for the meals still to come, leans on what you have most, and
/// around a session, light before and protein after. Plain arithmetic on the phone, no model.
struct NextMeal: Equatable {
    /// Foods eaten together, at the amounts they were logged.
    struct Plate: Equatable {
        let foods: [Meal]
        let nutrition: Nutrition
        /// The meal it was eaten as, last time.
        let kind: Meal.Kind
        /// How many days it was eaten.
        let times: Int

        /// "Chicken rice bowl", "Greek yogurt and berries", "Eggs, toast and coffee".
        var name: String {
            let names = foods.map(\.foodName)
            guard names.count > 1 else { return names.first ?? "" }
            return names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        }
    }

    /// Where today's training sits around the next meal.
    enum Training: Equatable {
        case none
        /// A session is planned later today.
        case before(SessionTime)
        /// A workout is already logged today.
        case after
    }

    let kind: Meal.Kind
    let plate: Plate
    /// One plain sentence on why it fits.
    let reason: String

    /// After a workout logged today; before one when the check-in plans a session and it
    /// usually starts within the next six hours; otherwise neither.
    static func training(workedOutToday: Bool, plansSession: Bool, time: SessionTime?, hour: Int) -> Training {
        if workedOutToday { return .after }
        guard plansSession, let time, let hours = time.hours, hour < hours.upperBound, hour >= hours.lowerBound - 6 else {
            return .none
        }
        return .before(time)
    }

    /// The meal times the day runs through; other meals (named by the user) never pass.
    private static let endHour: [Meal.Kind: Int] = [.breakfast: 11, .lunch: 15, .dinner: 21]

    /// The next meal not logged yet, and the meals still to come after it, as of `hour`.
    static func nextKind(loggedToday: Set<Meal.Kind>, hour: Int, kinds: [Meal.Kind]) -> (next: Meal.Kind, after: [Meal.Kind])? {
        let ahead = kinds.filter { $0 != .snack && !loggedToday.contains($0) && hour < (endHour[$0] ?? 24) }
        if let next = ahead.first { return (next, Array(ahead.dropFirst())) }
        if kinds.contains(.snack), !loggedToday.contains(.snack), hour < 22 { return (.snack, []) }
        return nil
    }

    /// The best options for the next meal, best first. Empty when nothing is left to eat today,
    /// every meal is logged, or there's no history to pick from.
    static func options(meals: [Meal], today: DayKey, hour: Int, left: Nutrition, training: Training,
                        kinds: [Meal.Kind] = Meal.Kind.allCases, limit: Int = 5) -> [NextMeal] {
        guard left.calories >= 150 else { return [] }
        let loggedToday = Set(meals.filter { DayKey($0.date) == today }.map(\.mealType))
        guard let (next, after) = nextKind(loggedToday: loggedToday, hour: hour, kinds: kinds) else { return [] }

        // The calories for this meal: an even share of what's left across the main meals still
        // to come; a snack is small.
        let share = next == .snack ? min(left.calories, 300) : left.calories / Double(1 + after.count)
        let proteinShare = left.protein * share / left.calories

        let scored: [(plate: Plate, score: Double)] = plates(from: meals, before: today).compactMap { plate -> (plate: Plate, score: Double)? in
            let n = plate.nutrition
            // Never past the day's calories, and a main meal isn't a bite.
            guard n.calories > 0, n.calories <= left.calories + 50 else { return nil }
            if next != .snack && n.calories < share * 0.3 { return nil }
            var score = abs(n.calories - share) / share
            if proteinShare > 1 {
                let short = max(0, proteinShare * 0.8 - n.protein) / proteinShare
                score += short * (training == .after ? 1.2 : 0.6)
            }
            if case .before = training {
                // Before a session: not heavy, and not much fat, which sits longest.
                if n.fats * 9 / n.calories > 0.35 { score += 0.3 }
                if n.calories > share * 1.1 { score += 0.2 }
            }
            if plate.kind != next { score += 0.35 }
            score -= 0.06 * Double(min(plate.times, 5))
            return (plate, score)
        }

        return scored.sorted { $0.score < $1.score }.prefix(limit).map { option in
            NextMeal(kind: next, plate: option.plate,
                     reason: reason(for: option.plate, next: next, after: after, left: left, training: training))
        }
    }

    /// Every plate eaten before today in the last 90 days, and each food on its own, the latest
    /// version of each, with how many days it was had.
    static func plates(from meals: [Meal], before today: DayKey) -> [Plate] {
        let since = today.adding(days: -90)
        let past = meals.filter { let day = DayKey($0.date); return day < today && day >= since }
        var found: [String: (plate: [Meal], day: DayKey, times: Int)] = [:]

        func add(_ foods: [Meal], on day: DayKey) {
            let key = foods.map { $0.foodName.trimmingCharacters(in: .whitespaces).lowercased() }.sorted().joined(separator: "|")
            guard !key.isEmpty else { return }
            if let seen = found[key] {
                found[key] = (seen.day >= day ? seen.plate : foods, max(seen.day, day), seen.times + 1)
            } else {
                found[key] = (foods, day, 1)
            }
        }

        let byPlate = Dictionary(grouping: past) { "\(DayKey($0.date).rawValue)|\($0.mealType.rawValue)" }
        for foods in byPlate.values {
            add(foods.sorted { $0.calories > $1.calories }, on: DayKey(foods[0].date))
            // Each food alone too, unless that is the whole plate.
            if foods.count > 1 {
                for food in foods { add([food], on: DayKey(food.date)) }
            }
        }
        return found.values.map { entry in
            let total = entry.plate.reduce(Nutrition.zero) { $0 + $1.nutrition }
            return Plate(foods: entry.plate, nutrition: total, kind: entry.plate[0].mealType, times: entry.times)
        }
        .sorted { $0.times != $1.times ? $0.times > $1.times : $0.name < $1.name }
    }

    private static func reason(for plate: Plate, next: Meal.Kind, after: [Meal.Kind], left: Nutrition, training: Training) -> String {
        let n = plate.nutrition
        switch training {
        case .after:
            let protein = Int(n.protein.rounded())
            let wanted = Int(left.protein.rounded())
            if wanted > 0 { return "After training, \(protein) g of the \(wanted) g protein left" }
        case .before(let time):
            if n.fats * 9 / n.calories <= 0.35 {
                return "Light on fat before your \(time.rawValue.lowercased()) session"
            }
        case .none:
            break
        }
        let remaining = Int((left.calories - n.calories).rounded())
        if let following = after.first {
            return "Leaves about \(max(0, remaining).formatted()) kcal for \(following.rawValue.lowercased())"
        }
        return remaining >= 100 ? "Leaves about \(remaining.formatted()) kcal for the rest of today" : "Brings today close to your target"
    }
}
