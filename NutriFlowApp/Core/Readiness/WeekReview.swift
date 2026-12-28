import Foundation

/// The week just finished, in numbers: training, food, protein, weight and sleep, each against
/// the week before; the lifts that went up; and at most one thing to look at this week, picked
/// by fixed rules from those numbers. Everything comes from the logs, nothing is written for it.
struct WeekReview: Equatable {
    struct Line: Equatable, Identifiable {
        let label: String
        let value: String
        /// Against the week before, when that week has the same kind of numbers.
        var change: String?
        var id: String { label }
    }

    /// Something worth a look this week, with a question the coach can take from there.
    struct Next: Equatable {
        let text: String
        let question: String?
    }

    let start: DayKey
    /// The last day, inclusive.
    let end: DayKey
    let lines: [Line]
    /// "Bench Press, 135 to 145 lb": lifts whose top set beat every session before the week.
    let lifts: [String]
    let next: Next?

    /// Enough logged to be worth showing.
    var isWorthShowing: Bool { lines.count >= 2 || !lifts.isEmpty }

    /// "Dec 1 to 7", or "Nov 30 to Dec 6".
    var period: String {
        let calendar = Calendar.current
        let first = start.startDate(calendar: calendar), last = end.startDate(calendar: calendar)
        let sameMonth = calendar.component(.month, from: first) == calendar.component(.month, from: last)
        let to = sameMonth ? last.formatted(.dateTime.day()) : last.formatted(.dateTime.month(.abbreviated).day())
        return "\(first.formatted(.dateTime.month(.abbreviated).day())) to \(to)"
    }

    /// The week before the one `today` is in.
    init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], weighIns: [WeighIn], goals: User.Goals,
         weekStart: WeekStart, today: DayKey, us: Bool, calendar: Calendar = .current) {
        let thisWeek = weekStart.start(of: today, calendar: calendar)
        let start = thisWeek.adding(days: -7, calendar: calendar)
        let end = thisWeek.adding(days: -1, calendar: calendar)
        let before = start.adding(days: -7, calendar: calendar)
        self.start = start
        self.end = end

        func inWeek(_ day: DayKey, from first: DayKey) -> Bool {
            day >= first && day <= first.adding(days: 6, calendar: calendar)
        }
        let week = Window(meals: meals, workouts: workouts, checkIns: checkIns, weighIns: weighIns) { inWeek($0, from: start) }
        let prior = Window(meals: meals, workouts: workouts, checkIns: checkIns, weighIns: weighIns) { inWeek($0, from: before) }

        var lines: [Line] = []

        // Training: sessions and time.
        if !week.workouts.isEmpty {
            let minutes = Int(week.workouts.reduce(0) { $0 + $1.duration })
            let count = week.workouts.count
            lines.append(Line(label: "Training",
                              value: "\(count) \(count == 1 ? "session" : "sessions"), \(Self.time(minutes))",
                              change: prior.workouts.isEmpty ? nil : Self.more(count - prior.workouts.count, of: "session")))
        }

        // Food: days logged and the usual day.
        let days = week.foodDays
        if !days.isEmpty {
            let average = days.values.reduce(0) { $0 + $1.calories } / Double(days.count)
            lines.append(Line(label: "Food", value: "\(days.count) of 7 days, about \(Int(average.rounded()).formatted()) kcal a day"))
            let onTarget = days.values.filter { $0.protein >= Double(goals.dailyProtein) * 0.9 }.count
            lines.append(Line(label: "Protein", value: "\(onTarget) of \(days.count) days near \(goals.dailyProtein) g"))
        }

        // Weight: first and last weigh-in of the week.
        let weights = week.weighIns.sorted { $0.dayKey < $1.dayKey }
        if weights.count >= 2, let first = weights.first, let last = weights.last {
            let unit = us ? "lb" : "kg"
            let shown = { (kg: Double) in WeightUnit.typed(fromKilograms: kg, system: us ? .us : .metric) }
            let delta = shown(last.kg) - shown(first.kg)
            lines.append(Line(label: "Weight", value: "\(shown(first.kg).fieldText) to \(shown(last.kg).fieldText) \(unit)",
                              change: abs(delta) < 0.1 ? "No change" : "\(abs(delta).fieldText) \(unit) \(delta < 0 ? "down" : "up")"))
        }

        // Sleep: the check-ins' average.
        if week.checkIns.count >= 2 {
            let average = week.checkIns.reduce(0) { $0 + $1.sleepHours } / Double(week.checkIns.count)
            var change: String?
            if prior.checkIns.count >= 2 {
                let was = prior.checkIns.reduce(0) { $0 + $1.sleepHours } / Double(prior.checkIns.count)
                let minutes = Int(((average - was) * 60 / 5).rounded() * 5)
                change = minutes == 0 ? "Same as the week before" : "\(abs(minutes)) min \(minutes > 0 ? "more" : "less") a night"
            }
            lines.append(Line(label: "Sleep", value: "\(Self.time(Int((average * 60).rounded()))) a night", change: change))
        }
        self.lines = lines

        // Lifts: a top set heavier than any before the week.
        let earlier = workouts.filter { DayKey($0.date, calendar: calendar) < start }
        var lifts: [String] = []
        var seen = Set<String>()
        for exercise in week.workouts.sorted(by: { $0.date < $1.date }).flatMap({ $0.exercises ?? [] }) {
            let key = exercise.name.lowercased()
            guard seen.insert(key).inserted else { continue }
            let top = week.workouts.flatMap { ($0.exercises ?? []).filter { $0.name.lowercased() == key } }
                .flatMap(\.sets).compactMap(\.weightKg).max()
            let best = earlier.flatMap { ($0.exercises ?? []).filter { $0.name.lowercased() == key } }
                .flatMap(\.sets).compactMap(\.weightKg).max()
            guard let top, let best, top > best + 0.1 else { continue }
            let unit = us ? "lb" : "kg"
            lifts.append("\(exercise.name), \(WeightUnit.shown(best, us: us).fieldText) to \(WeightUnit.shown(top, us: us).fieldText) \(unit)")
        }
        self.lifts = Array(lifts.prefix(3))

        // One thing to look at, the first rule that holds.
        let short = days.values.filter { $0.protein < Double(goals.dailyProtein) * 0.9 }.count
        if days.count >= 3, short * 2 >= days.count, let low = week.lowestProteinMeal {
            next = Next(text: "Protein was short on \(short) days. \(low.name) averaged \(Int(low.grams.rounded())) g.",
                        question: "Help me get more protein at \(low.name.lowercased())")
        } else if !week.workouts.isEmpty, week.workouts.count < goals.weeklyWorkouts {
            next = Next(text: "\(week.workouts.count) of the \(goals.weeklyWorkouts) sessions you aim for.",
                        question: "Plan my training week so I get \(goals.weeklyWorkouts) sessions in")
        } else if week.checkIns.count >= 3,
                  case let average = week.checkIns.reduce(0, { $0 + $1.sleepHours }) / Double(week.checkIns.count), average < 7 {
            next = Next(text: "Sleep averaged \(Self.time(Int((average * 60).rounded()))).",
                        question: "How should I train this week on short sleep?")
        } else if days.count > 0, days.count < 4 {
            next = Next(text: "Food was logged on \(days.count) days, so the food numbers are rough.", question: nil)
        } else {
            next = nil
        }
    }

    // MARK: Helpers

    /// One week's logs.
    private struct Window {
        let meals: [Meal]
        let workouts: [Workout]
        let checkIns: [CheckIn]
        let weighIns: [WeighIn]

        init(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], weighIns: [WeighIn], contains: (DayKey) -> Bool) {
            self.meals = meals.filter { contains(DayKey($0.date)) }
            self.workouts = workouts.filter { contains(DayKey($0.date)) }
            self.checkIns = checkIns.filter { contains($0.dayKey) }
            self.weighIns = weighIns.filter { contains($0.dayKey) }
        }

        /// Each day with food logged, and its totals.
        var foodDays: [DayKey: (calories: Double, protein: Double)] {
            meals.reduce(into: [:]) { days, meal in
                let day = DayKey(meal.date)
                let total = days[day] ?? (0, 0)
                days[day] = (total.calories + meal.calories, total.protein + meal.protein)
            }
        }

        /// The meal with the least protein on average, on days it was logged.
        var lowestProteinMeal: (name: String, grams: Double)? {
            let byMeal = Dictionary(grouping: meals) { $0.mealType.rawValue }
            return byMeal.compactMap { name, meals -> (String, Double)? in
                let days = Set(meals.map { DayKey($0.date) }).count
                guard days >= 2 else { return nil }
                return (name, meals.reduce(0) { $0 + $1.protein } / Double(days))
            }
            .min { $0.1 < $1.1 }
        }
    }

    /// "1 more session than the week before", "2 fewer", or "Same as the week before".
    private static func more(_ difference: Int, of noun: String) -> String {
        if difference == 0 { return "Same as the week before" }
        let plural = abs(difference) == 1 ? noun : noun + "s"
        return "\(abs(difference)) \(difference > 0 ? "more" : "fewer") \(plural) than the week before"
    }

    /// "45 min", "3 h 10 min".
    static func time(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
