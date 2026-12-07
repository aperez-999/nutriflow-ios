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

/// What the check-in makes of today: one session (or rest) that fits the time there is, leaves
/// sore areas alone and matches readiness, and the food change that goes with it.
struct DayPlan: Equatable {
    /// "40 min upper body", or "Rest day".
    let session: String
    /// "Moderate. Legs rest."
    let detail: String
    /// What changes on the plate today, when something does.
    let fuel: String?

    /// One sentence for Today's header.
    var sentence: String { "\(session). \(detail)" }

    static func make(checkIn: CheckIn, level: Readiness.Level, goals: User.Goals, lastWorkout: String? = nil) -> DayPlan {
        let sore = Set(checkIn.soreAreas ?? [])
        let minutes = checkIn.minutesAvailable ?? 45
        let fuel = FuelTargets.note(goals: goals, level: level, checkIn: checkIn)
        let resting = sore.isEmpty ? nil : "\(list(sore)) \(sore.count == 1 ? "rests" : "rest")."

        if minutes == 0 {
            return DayPlan(session: "Rest day", detail: resting ?? "A walk or some stretching still counts.", fuel: fuel)
        }
        let focus = Self.focus(sore: sore, level: level, lastWorkout: lastWorkout)
        let length = minutes >= 60 ? "60 min" : "\(minutes) min"
        let intensity: String = switch level {
        case _ where focus == "easy walk or mobility": "Easy"
        case .high: "Hard"
        case .moderate: "Moderate"
        case .low: "Easy"
        }
        return DayPlan(session: "\(length) \(focus)", detail: [intensity + ".", resting].compactMap { $0 }.joined(separator: " "), fuel: fuel)
    }

    /// What to train: whatever isn't sore, turning from what was trained last when nothing is.
    private static func focus(sore: Set<BodyArea>, level: Readiness.Level, lastWorkout: String?) -> String {
        let upperSore = sore.intersection(BodyArea.upper).count
        if level == .low || sore.count >= 4 || (sore.contains(.legs) && upperSore >= 2) {
            return "easy walk or mobility"
        }
        if sore.contains(.legs) { return "upper body" }
        if upperSore > 0 { return "lower body" }
        let last = (lastWorkout ?? "").lowercased()
        if ["leg", "squat", "lower", "deadlift", "run", "lunge"].contains(where: last.contains) { return "upper body" }
        if ["upper", "push", "pull", "chest", "back", "arm", "shoulder", "bench"].contains(where: last.contains) { return "lower body" }
        return "full body"
    }

    /// "Legs", "Legs and back", "Legs, back and arms", in the order the check-in lists them.
    private static func list(_ areas: Set<BodyArea>) -> String {
        let names = BodyArea.allCases.filter(areas.contains).map(\.rawValue)
        let joined = names.count <= 1 ? names.joined()
            : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        return joined.prefix(1).uppercased() + joined.dropFirst()
    }
}
