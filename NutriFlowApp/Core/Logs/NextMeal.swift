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
        /// A hard session tomorrow, said the evening before: carbs to fill up on.
        case hardTomorrow
    }

    /// Where "Training hard tomorrow" is kept: the day it's for.
    static let hardTomorrowKey = "hardTomorrow"

    let kind: Meal.Kind
    let plate: Plate
    /// One plain sentence on why it fits.
    let reason: String

    /// What the coach is asked when "Why this?" is tapped.
    static func whyQuestion(_ meal: NextMeal) -> String {
        let n = meal.plate.nutrition
        return "Why is \(meal.plate.name.lowercased()) a good \(meal.kind.rawValue.lowercased()) for me today? "
            + "It’s \(Int(n.calories.rounded()).formatted()) kcal and \(Int(n.protein.rounded())) g protein."
    }

    /// After a workout logged today; before one when the check-in plans a session and it
    /// usually starts within the next six hours; otherwise neither.
    /// From 3 pm, a hard session tomorrow when nothing about today comes first.
    static func training(workedOutToday: Bool, plansSession: Bool, time: SessionTime?, hour: Int,
                         hardTomorrow: Bool = false) -> Training {
        if workedOutToday { return .after }
        if plansSession, let time, let hours = time.hours, hour < hours.upperBound, hour >= hours.lowerBound - 6 {
            return .before(time)
        }
        return hardTomorrow && hour >= 15 ? .hardTomorrow : .none
    }

    /// The share of a plate's calories from carbs.
    private static func carbShare(_ n: Nutrition) -> Double { n.calories > 0 ? n.carbs * 4 / n.calories : 0 }

    /// The first meal not logged yet, in the day's order, and the main meals after it. Breakfast
    /// is over at 11, and the day at 10 at night; a later meal missed stays next until it's in.
    static func nextKind(loggedToday: Set<Meal.Kind>, hour: Int, kinds: [Meal.Kind]) -> (next: Meal.Kind, after: [Meal.Kind])? {
        guard hour < 22 else { return nil }
        let open = kinds.filter { !loggedToday.contains($0) && !($0 == .breakfast && hour >= 11) }
        guard let next = open.first else { return nil }
        return (next, open.dropFirst().filter { $0 != .snack })
    }

    /// What you usually have for `kind`, put together from the last 30 days of it: the foods
    /// that keep coming back (on at least two of those days, and a third of them) and that you
    /// eat together, each at the amount you last had it. Foods that take each other's place,
    /// chicken one day and ground beef the next, take turns: the one you had longer ago.
    static func usualPlate(for kind: Meal.Kind, meals: [Meal], before today: DayKey) -> Plate? {
        let since = today.adding(days: -30)
        let past = meals.filter { let day = DayKey($0.date); return $0.mealType == kind && day < today && day >= since }
        let dayCount = Set(past.map { DayKey($0.date) }).count
        guard dayCount >= 2 else { return nil }

        var foods: [String: (days: Set<DayKey>, latest: Meal)] = [:]
        for meal in past {
            let key = meal.foodName.trimmingCharacters(in: .whitespaces).lowercased()
            guard !key.isEmpty else { continue }
            var entry = foods[key] ?? ([], meal)
            entry.days.insert(DayKey(meal.date))
            if meal.date >= entry.latest.date { entry.latest = meal }
            foods[key] = entry
        }
        let needed = max(2, (dayCount + 2) / 3)
        var left = foods.filter { $0.value.days.count >= needed }
            .sorted { $0.value.days.count != $1.value.days.count ? $0.value.days.count > $1.value.days.count : $0.key < $1.key }
        var chosen: [(days: Set<DayKey>, latest: Meal)] = []
        func goesWithChosen(_ days: Set<DayKey>) -> Bool { chosen.allSatisfy { !$0.days.isDisjoint(with: days) } }

        while chosen.count < 5, let candidate = left.first(where: { goesWithChosen($0.value.days) }) {
            // Never eaten with the candidate, but fits the rest: one or the other.
            let turns = left.filter { $0.key == candidate.key
                || (goesWithChosen($0.value.days) && $0.value.days.isDisjoint(with: candidate.value.days)) }
            let pick = turns.min { ($0.value.days.max() ?? today) < ($1.value.days.max() ?? today) }!
            chosen.append(pick.value)
            let taken = Set(turns.map(\.key))
            left.removeAll { taken.contains($0.key) }
        }
        guard !chosen.isEmpty else { return nil }
        // Named biggest first: "White rice, Chicken breast and Black beans".
        let plate = chosen.map(\.latest).sorted { $0.calories > $1.calories }
        return Plate(foods: plate, nutrition: plate.reduce(.zero) { $0 + $1.nutrition }, kind: kind, times: dayCount)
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
            if training == .hardTomorrow {
                // The evening before a hard day: carbs, so there's fuel in the morning.
                score += max(0, 0.45 - carbShare(n)) * 1.5
            }
            if plate.kind != next { score += 0.35 }
            score -= 0.06 * Double(min(plate.times, 5))
            return (plate, score)
        }

        // Your usual one first, when it fits what's left.
        var usual: NextMeal?
        if let plate = usualPlate(for: next, meals: meals, before: today), plate.nutrition.calories <= left.calories + 50 {
            let fit = reason(for: plate, next: next, after: after, left: left, training: training)
            usual = NextMeal(kind: next, plate: plate,
                             reason: training == .none ? "Your usual \(next.rawValue.lowercased()), \(fit.prefix(1).lowercased() + fit.dropFirst())" : fit)
        }
        let others = scored.sorted { $0.score < $1.score }
            .filter { option in usual.map { Set($0.plate.foods.map(\.foodName)) != Set(option.plate.foods.map(\.foodName)) } ?? true }
            .map { NextMeal(kind: next, plate: $0.plate, reason: reason(for: $0.plate, next: next, after: after, left: left, training: training)) }
        return Array(([usual].compactMap { $0 } + others).prefix(limit))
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
        case .hardTomorrow:
            if carbShare(n) >= 0.4 {
                return "Carbs tonight for tomorrow’s hard session"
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
