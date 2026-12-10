import Foundation

/// What a day of logs comes to, for patterns.
struct DayFacts: Equatable {
    let day: DayKey
    let calories: Double
    let protein: Double
    let hadBreakfast: Bool
    let trained: Bool
    /// From that morning's check-in, when there was one.
    let sleepHours: Double?
    /// The next morning's check-in energy, 1 to 5.
    let nextEnergy: Int?

    /// Every day with food logged in the 60 days before today (today isn't over yet).
    static func days(meals: [Meal], workouts: [Workout], checkIns: [CheckIn], today: DayKey) -> [DayFacts] {
        let since = today.adding(days: -60)
        let foods = Dictionary(grouping: meals) { DayKey($0.date) }
        let trainedDays = Set(workouts.map { DayKey($0.date) })
        let checkIn = Dictionary(checkIns.map { ($0.dayKey, $0) }, uniquingKeysWith: { a, _ in a })
        return foods.compactMap { day, meals in
            guard day < today, day >= since else { return nil }
            return DayFacts(day: day, calories: meals.reduce(0) { $0 + $1.calories }, protein: meals.reduce(0) { $0 + $1.protein },
                            hadBreakfast: meals.contains { $0.mealType == .breakfast }, trained: trainedDays.contains(day),
                            sleepHours: checkIn[day]?.sleepHours, nextEnergy: checkIn[day.adding(days: 1)]?.energy)
        }
        .sorted { $0.day < $1.day }
    }
}

/// Something that keeps showing up in the logs, with the days it's from. Only plain counts
/// and averages, only with enough days on both sides, and only when the gap is big enough to
/// matter. Said as what happened, never as what caused what.
struct Pattern: Identifiable, Equatable {
    let id: Experiment.Kind
    /// "After days you hit your protein, you woke up with more energy"
    let headline: String
    /// "3.9 against 3.1 out of 5, from 8 and 6 days"
    let detail: String

    /// Days needed on each side of a comparison.
    static let minimumDays = 4

    static func find(in days: [DayFacts], targets: FuelTargets) -> [Pattern] {
        [protein(days, targets), sleep(days, targets), breakfast(days, targets), restDays(days), weekends(days)]
            .compactMap { $0 }
    }

    private static func average(_ values: [Double]) -> Double { values.reduce(0, +) / Double(max(values.count, 1)) }
    private static func one(_ value: Double) -> String { ((value * 10).rounded() / 10).fieldText }
    private static func days(_ count: Int) -> String { count == 1 ? "1 day" : "\(count) days" }

    private static func protein(_ days: [DayFacts], _ targets: FuelTargets) -> Pattern? {
        let rated = days.filter { $0.nextEnergy != nil }
        let hit = rated.filter { $0.protein >= Double(targets.protein) * 0.9 }
        let missed = rated.filter { $0.protein < Double(targets.protein) * 0.9 }
        guard hit.count >= minimumDays, missed.count >= minimumDays else { return nil }
        let (a, b) = (average(hit.map { Double($0.nextEnergy!) }), average(missed.map { Double($0.nextEnergy!) }))
        guard abs(a - b) >= 0.4 else { return nil }
        return Pattern(id: .protein,
                       headline: "After days you hit your protein, you woke up with \(a > b ? "more" : "less") energy",
                       detail: "\(one(a)) against \(one(b)) out of 5, from \(hit.count) and \(missed.count) days")
    }

    private static func sleep(_ days: [DayFacts], _ targets: FuelTargets) -> Pattern? {
        let short = days.filter { ($0.sleepHours ?? 99) < 6.5 }
        let rested = days.filter { ($0.sleepHours ?? 0) >= 7 }
        guard short.count >= minimumDays, rested.count >= minimumDays else { return nil }
        let gap = average(short.map(\.calories)) - average(rested.map(\.calories))
        guard abs(gap) >= 150 else { return nil }
        return Pattern(id: .sleep,
                       headline: "After short nights you ate \(Int(abs(gap).rounded()).formatted()) kcal \(gap > 0 ? "more" : "less")",
                       detail: "Under 6.5 hours on \(Self.days(short.count)), 7 or more on \(Self.days(rested.count))")
    }

    private static func breakfast(_ days: [DayFacts], _ targets: FuelTargets) -> Pattern? {
        let target = Double(targets.calories)
        func within(_ day: DayFacts) -> Bool { abs(day.calories - target) <= target * 0.1 }
        let with = days.filter(\.hadBreakfast), without = days.filter { !$0.hadBreakfast }
        guard with.count >= minimumDays, without.count >= minimumDays else { return nil }
        let (a, b) = (with.filter(within).count, without.filter(within).count)
        let gap = Double(a) / Double(with.count) - Double(b) / Double(without.count)
        guard abs(gap) >= 0.25 else { return nil }
        return Pattern(id: .breakfast,
                       headline: "Days with breakfast ended closer to your calories",
                       detail: "\(a) of \(with.count) with it, \(b) of \(without.count) without")
            .flipped(if: gap < 0, headline: "Days without breakfast ended closer to your calories")
    }

    private static func restDays(_ days: [DayFacts]) -> Pattern? {
        let trained = days.filter(\.trained), rest = days.filter { !$0.trained }
        guard trained.count >= minimumDays, rest.count >= minimumDays else { return nil }
        let (a, b) = (average(trained.map(\.protein)), average(rest.map(\.protein)))
        guard a - b >= 15 else { return nil }
        return Pattern(id: .restProtein,
                       headline: "Rest days run \(Int((a - b).rounded())) g lower on protein",
                       detail: "\(Int(b.rounded())) g on \(Self.days(rest.count)) off, \(Int(a.rounded())) g on \(Self.days(trained.count)) training")
    }

    private static func weekends(_ days: [DayFacts]) -> Pattern? {
        let calendar = Calendar.current
        func isWeekend(_ day: DayFacts) -> Bool { calendar.isDateInWeekend(day.day.storedDate()) }
        let weekend = days.filter(isWeekend), weekday = days.filter { !isWeekend($0) }
        guard weekend.count >= minimumDays, weekday.count >= minimumDays else { return nil }
        let gap = average(weekend.map(\.calories)) - average(weekday.map(\.calories))
        guard gap >= 250 else { return nil }
        return Pattern(id: .weekends,
                       headline: "Weekends run \(Int(gap.rounded()).formatted()) kcal over weekdays",
                       detail: "From \(Self.days(weekend.count)) at the weekend and \(weekday.count) weekdays")
    }

    private func flipped(if flip: Bool, headline: String) -> Pattern {
        flip ? Pattern(id: id, headline: headline, detail: detail) : self
    }
}

/// Two weeks of one change, to see what it does: a habit to keep each day, and the number the
/// pattern was about, during the two weeks against the two before. Kept on this phone.
struct Experiment: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case protein, sleep, breakfast, restProtein, weekends
        var id: String { rawValue }

        /// "Hit your protein every day"
        var title: String {
            switch self {
            case .protein: "Hit your protein every day"
            case .sleep: "Sleep 7 hours or more"
            case .breakfast: "Log a breakfast every day"
            case .restProtein: "Hit your protein on rest days too"
            case .weekends: "Stay within your calories at weekends"
            }
        }
    }

    static let storageKey = "experiment"
    static let length = 14

    let kind: Kind
    let start: DayKey

    init(kind: Kind, start: DayKey) {
        self.kind = kind
        self.start = start
    }

    /// From "breakfast|2026-12-09".
    init?(stored: String) {
        let parts = stored.split(separator: "|").map(String.init)
        guard parts.count == 2, let kind = Kind(rawValue: parts[0]), let start = DayKey(rawValue: parts[1]) else { return nil }
        self.init(kind: kind, start: start)
    }

    var stored: String { "\(kind.rawValue)|\(start.rawValue)" }
    var end: DayKey { start.adding(days: Self.length) }

    /// 1 on the first day; past `length` once it's over.
    func dayNumber(today: DayKey) -> Int {
        let calendar = Calendar.current
        return (calendar.dateComponents([.day], from: start.startDate(), to: today.startDate()).day ?? 0) + 1
    }

    func isOver(today: DayKey) -> Bool { today >= end }

    /// Whether the habit was kept on a day; nil when the day can't say (no check-in for
    /// sleep, a training day for rest-day protein, a weekday for weekends).
    func kept(_ day: DayFacts, targets: FuelTargets) -> Bool? {
        switch kind {
        case .protein: day.protein >= Double(targets.protein) * 0.9
        case .sleep: day.sleepHours.map { $0 >= 7 }
        case .breakfast: day.hadBreakfast
        case .restProtein: day.trained ? nil : day.protein >= Double(targets.protein) * 0.9
        case .weekends: Calendar.current.isDateInWeekend(day.day.storedDate()) ? day.calories <= Double(targets.calories) * 1.1 : nil
        }
    }

    /// "Log a breakfast every day. Day 5 of 14, kept 4 of 4 days so far", for the coach.
    func progress(days: [DayFacts], targets: FuelTargets, today: DayKey) -> String {
        let result = summary(days: days, targets: targets, today: today)
        let over = isOver(today: today)
        let when = over ? "Finished" : "Day \(min(dayNumber(today: today), Self.length)) of \(Self.length)"
        let kept = result.counted == 0 ? "nothing to count yet" : "kept \(result.kept) of \(result.counted) days\(over ? "" : " so far")"
        return ["\(kind.title). \(when), \(kept)", result.outcome].compactMap { $0 }.joined(separator: ". ")
    }

    /// How it went, so far or in the end: the days kept, and the number it was for against the
    /// two weeks before.
    func summary(days: [DayFacts], targets: FuelTargets, today: DayKey) -> (kept: Int, counted: Int, outcome: String?) {
        let during = days.filter { $0.day >= start && $0.day < min(end, today) }
        let before = days.filter { $0.day >= start.adding(days: -Self.length) && $0.day < start }
        let results = during.compactMap { kept($0, targets: targets) }
        return (results.filter { $0 }.count, results.count, outcome(during: during, before: before, targets: targets))
    }

    private func outcome(during: [DayFacts], before: [DayFacts], targets: FuelTargets) -> String? {
        func average(_ days: [DayFacts], _ value: (DayFacts) -> Double?) -> Double? {
            let values = days.compactMap(value)
            return values.count >= 3 ? values.reduce(0, +) / Double(values.count) : nil
        }
        func one(_ value: Double) -> String { ((value * 10).rounded() / 10).fieldText }
        switch kind {
        case .protein:
            guard let now = average(during, { $0.nextEnergy.map(Double.init) }),
                  let then = average(before, { $0.nextEnergy.map(Double.init) }) else { return nil }
            return "Morning energy \(one(now)) out of 5, against \(one(then)) the two weeks before"
        case .sleep:
            guard let now = average(during, \.calories), let then = average(before, \.calories) else { return nil }
            return "\(Int(now.rounded()).formatted()) kcal a day, against \(Int(then.rounded()).formatted()) the two weeks before"
        case .breakfast, .weekends:
            let target = Double(targets.calories)
            func share(_ days: [DayFacts]) -> String? {
                let counted = kind == .weekends ? days.filter { Calendar.current.isDateInWeekend($0.day.storedDate()) } : days
                guard counted.count >= 2 else { return nil }
                return "\(counted.filter { abs($0.calories - target) <= target * 0.1 }.count) of \(counted.count)"
            }
            guard let now = share(during), let then = share(before) else { return nil }
            return "Within your calories \(now) days, against \(then) the two weeks before"
        case .restProtein:
            let rest = { (days: [DayFacts]) in days.filter { !$0.trained } }
            guard let now = average(rest(during), \.protein), let then = average(rest(before), \.protein) else { return nil }
            return "\(Int(now.rounded())) g protein on rest days, against \(Int(then.rounded())) g the two weeks before"
        }
    }
}
