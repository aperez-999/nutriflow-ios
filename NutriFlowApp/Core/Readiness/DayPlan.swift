import Foundation

/// Where a check-in can say it's sore.
enum BodyArea: String, Codable, CaseIterable, Identifiable {
    case legs, back, chest, shoulders, arms, core
    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    static let upper: Set<BodyArea> = [.back, .chest, .shoulders, .arms]
}

/// How the check-in asks for energy: three plain choices, kept as the 1-to-5 scale the API and
/// the readiness score use.
enum EnergyChoice: String, CaseIterable, Identifiable {
    case low = "Low", ok = "OK", high = "High"
    var id: String { rawValue }

    var rating: Int {
        switch self {
        case .low: 2
        case .ok: 3
        case .high: 4
        }
    }

    /// As said in a sentence: "energy low", "energy OK".
    var spoken: String { self == .ok ? "OK" : rawValue.lowercased() }

    /// How the check-in asks it: Tired, Fine, Great.
    var feeling: String {
        switch self {
        case .low: "Tired"
        case .ok: "Fine"
        case .high: "Great"
        }
    }

    init(rating: Int) {
        self = rating <= 2 ? .low : rating >= 4 ? .high : .ok
    }
}

/// The time there is to train, as the check-in offers it.
enum TrainingTime: Int, CaseIterable, Identifiable {
    case rest = 0, short = 30, medium = 45, long = 60
    var id: Int { rawValue }

    var title: String {
        switch self {
        case .rest: "Rest"
        case .short: "30 min"
        case .medium: "45 min"
        case .long: "60+ min"
        }
    }

    init(minutes: Int?) {
        guard let minutes else { self = .medium; return }
        self = Self.allCases.last { $0.rawValue <= minutes } ?? .rest
    }
}

extension CheckIn {
    /// The 1-to-5 soreness the readiness score reads, from how many areas are sore.
    static func soreness(for areas: [BodyArea]) -> Int {
        switch areas.count {
        case 0: 1
        case 1: 2
        case 2: 3
        case 3...5: 4
        default: 5
        }
    }
}

/// What a day can be set to in place of the plan's pick: a kind of session, or rest.
enum PlanChoice: Equatable, Hashable {
    case day(SplitDay)
    case rest

    /// As kept on this phone: "rest", or the split day's name.
    var rawValue: String {
        switch self {
        case .day(let day): day.rawValue
        case .rest: "rest"
        }
    }

    init?(rawValue: String) {
        if rawValue == "rest" { self = .rest; return }
        guard let day = SplitDay(rawValue: rawValue) else { return nil }
        self = .day(day)
    }
}

/// What the check-in makes of today: one session (or rest) that fits the time there is, comes
/// next in the split you follow and leaves sore areas alone. A choice made on Today wins.
struct DayPlan: Equatable {
    /// "Pull, 45 min", or "Rest day".
    let session: String
    /// "Moderate. Legs rest."
    let detail: String
    /// The kind of session; nil on a rest or mobility day.
    let focus: SplitDay?
    /// The time there is, 0 on a rest day.
    let minutes: Int

    var isRest: Bool { minutes == 0 }

    /// In a sentence: "a 45 min pull session", "a rest day".
    var spoken: String {
        guard !isRest else { return "a rest day" }
        return "a \(minutes >= 60 ? "60 min" : "\(minutes) min") \(focus?.planTitle.lowercased() ?? "mobility") session"
    }

    /// - Parameters:
    ///   - history: workouts before today, newest first or not.
    ///   - program: the split you follow; nil reads it from the last two weeks.
    static func make(checkIn: CheckIn, level: Readiness.Level, history: [Workout] = [],
                     program: SplitProgram? = nil, choice: PlanChoice? = nil, now: Date = .now) -> DayPlan {
        let sore = Set(checkIn.soreAreas ?? [])
        let minutes = checkIn.minutesAvailable ?? 45
        let resting = sore.isEmpty ? nil : "\(list(sore)) \(sore.count == 1 ? "rests" : "rest")."

        if minutes == 0 || choice == .rest {
            return DayPlan(session: "Rest day", detail: resting ?? "A walk or some stretching.", focus: nil, minutes: 0)
        }
        let length = minutes >= 60 ? "60 min" : "\(minutes) min"
        let intensity = switch level {
        case .high: "Hard."
        case .moderate: "Moderate."
        case .low: "Easy, lighter than last time."
        }

        // Picked on Today: that session, said plainly when it works something sore.
        if case .day(let day) = choice {
            let worked = sore.intersection(day.areas)
            let note = worked.isEmpty ? resting : "\(list(worked)) \(worked.count == 1 ? "is" : "are") sore, so go lighter."
            return DayPlan(session: "\(day.planTitle), \(length)", detail: [intensity, note].compactMap { $0 }.joined(separator: " "),
                           focus: day, minutes: minutes)
        }

        guard let day = next(sore: sore, history: history, program: program, now: now) else {
            return DayPlan(session: "Mobility, \(min(minutes, 30)) min",
                           detail: ["Easy. A walk or stretching.", resting].compactMap { $0 }.joined(separator: " "),
                           focus: nil, minutes: min(minutes, 30))
        }
        return DayPlan(session: "\(day.planTitle), \(length)", detail: [intensity, resting].compactMap { $0 }.joined(separator: " "),
                       focus: day, minutes: minutes)
    }

    /// The session that comes next. In a split: the day after the last one trained, passing
    /// over any that work something sore. Without one: whatever wasn't trained last and isn't
    /// sore. Nil when too much is sore for anything but mobility.
    static func next(sore: Set<BodyArea>, history: [Workout], program: SplitProgram?, now: Date = .now) -> SplitDay? {
        let upperSore = sore.intersection(BodyArea.upper).count
        if sore.count >= 4 || (sore.contains(.legs) && upperSore >= 2) { return nil }
        let past = history.filter { $0.date < Calendar.current.startOfDay(for: now) }.sorted { $0.date > $1.date }
        let twoWeeksAgo = Calendar.current.date(byAdding: .day, value: -14, to: now) ?? now
        let program = program ?? SplitProgram(days: past.filter { $0.date >= twoWeeksAgo }.compactMap(SplitDay.init))

        if let program {
            let days = program.days
            let last = past.lazy.compactMap(SplitDay.init).first(where: days.contains)
            let start = last.flatMap { days.firstIndex(of: $0) }.map { ($0 + 1) % days.count } ?? 0
            let order = days[start...] + days[..<start]
            return order.first { $0.areas.isDisjoint(with: sore) }
        }
        if sore.contains(.legs) { return .upper }
        if upperSore > 0 { return .lower }
        switch past.lazy.compactMap(SplitDay.init).first {
        case .legs?, .lower?: return .upper
        case .push?, .pull?, .upper?, .chest?, .back?, .shoulders?, .arms?, .chestBack?, .shouldersArms?: return .lower
        default: return .fullBody
        }
    }

    /// "Legs", "Legs and back", "Legs, back and arms", in the order the check-in lists them.
    private static func list(_ areas: Set<BodyArea>) -> String {
        let names = BodyArea.allCases.filter(areas.contains).map(\.rawValue)
        let joined = names.count <= 1 ? names.joined()
            : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }
}
