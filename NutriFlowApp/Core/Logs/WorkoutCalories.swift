import Foundation

/// What a workout burned, from standard formulas rather than a flat rate per minute:
/// - treadmill, runs and walks: the ACSM walking and running equations, from speed and incline;
/// - everything else: MET values from the Compendium of Physical Activities, × weight × hours.
/// They are active calories, as a watch counts them: what resting would have burned anyway is
/// left out, since the food targets already count it. A lifting session counts its rests, so it
/// is measured as a whole session, not per exercise.
enum WorkoutCalories {
    /// Used when no weight is known.
    static let fallbackKg = 70.0

    /// A whole lifting session (Compendium: resistance training, light 3.5, moderate 5, vigorous 6).
    static func lifting(effort: Workout.Intensity, minutes: Double, kg: Double) -> Double {
        let met = switch effort { case .low: 3.5; case .medium: 5.0; case .high: 6.0 }
        return fromMET(met, minutes: minutes, kg: kg)
    }

    /// Treadmill (with incline), outdoor runs and walks (flat), from the ACSM equations: walking
    /// below 6.5 km/h, running from there.
    static func moving(kmh: Double, inclinePercent: Double, minutes: Double, kg: Double) -> Double {
        let metresPerMinute = kmh * 1000 / 60
        let grade = max(inclinePercent, 0) / 100
        let vo2 = kmh < 6.5
            ? 0.1 * metresPerMinute + 1.8 * metresPerMinute * grade
            : 0.2 * metresPerMinute + 0.9 * metresPerMinute * grade
        // ml O₂ per kg per minute → litres a minute → about 5 kcal a litre.
        return vo2 * kg / 1000 * 5 * minutes
    }

    static func fromMET(_ met: Double, minutes: Double, kg: Double) -> Double {
        // One MET is resting.
        max(met - 1, 0) * kg * minutes / 60
    }
}

/// The kinds of cardio people log, and how each is measured.
enum CardioActivity: String, CaseIterable, Identifiable {
    case treadmill = "Treadmill", run = "Run", walk = "Walk", bike = "Bike", elliptical = "Elliptical"
    case rower = "Rower", stairs = "Stair climber", swim = "Swim", jumpRope = "Jump rope", hiit = "HIIT"

    var id: String { rawValue }

    /// Measured by speed (and incline on a treadmill) instead of effort.
    var usesSpeed: Bool { [.treadmill, .run, .walk].contains(self) }
    var usesIncline: Bool { self == .treadmill }

    /// The machine a name points at ("Morning run", "Spin class"); a run when it says nothing.
    init(matching name: String) {
        let name = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        self = switch true {
        case has("treadmill"): .treadmill
        case has("walk"): .walk
        case has("bike", "cycl", "spin"): .bike
        case has("ellip", "cross trainer"): .elliptical
        case has("row"): .rower
        case has("stair", "step"): .stairs
        case has("swim"): .swim
        case has("rope"): .jumpRope
        case has("hiit", "circuit", "interval"): .hiit
        default: .run
        }
    }

    /// A typical speed to start from, in km/h.
    var startingKmh: Double {
        switch self {
        case .treadmill: 5.5
        case .run: 10
        default: 5
        }
    }

    /// Compendium METs at light, moderate and hard effort.
    func met(_ effort: Workout.Intensity) -> Double {
        let (light, moderate, hard): (Double, Double, Double) = switch self {
        case .bike: (4.8, 6.8, 8.8)          // stationary cycling, by watts
        case .elliptical: (4.6, 5.0, 6.7)
        case .rower: (4.8, 7.0, 8.5)
        case .stairs: (6.0, 8.0, 9.0)
        case .swim: (5.8, 7.0, 9.8)          // laps, freestyle
        case .jumpRope: (8.8, 11.8, 12.3)
        case .hiit: (4.3, 6.0, 8.0)          // circuits
        case .treadmill, .run, .walk: (4.3, 7.0, 9.8)
        }
        return switch effort { case .low: light; case .medium: moderate; case .high: hard }
    }
}

/// Everything that isn't lifting or cardio.
enum OtherActivity: String, CaseIterable, Identifiable {
    case yoga = "Yoga", pilates = "Pilates", stretching = "Stretching", hike = "Hike", sport = "Sport"

    var id: String { rawValue }

    /// What a name points at, else what its kind suggests.
    init(matching name: String, type: Workout.Kind) {
        let name = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        self = switch true {
        case has("yoga"): .yoga
        case has("pilates"): .pilates
        case has("stretch", "mobility"): .stretching
        case has("hike", "hiking"): .hike
        default: type == .flexibility ? .stretching : .sport
        }
    }

    var type: Workout.Kind {
        switch self {
        case .yoga, .pilates, .stretching: .flexibility
        case .sport: .sports
        case .hike: .other
        }
    }

    func met(_ effort: Workout.Intensity) -> Double {
        let (light, moderate, hard): (Double, Double, Double) = switch self {
        case .yoga: (2.5, 3.0, 4.0)          // hatha to power yoga
        case .pilates: (2.8, 3.0, 3.8)
        case .stretching: (2.3, 2.3, 2.8)
        case .hike: (5.3, 6.0, 7.8)
        case .sport: (4.5, 6.5, 8.0)         // a casual game to a competitive one
        }
        return switch effort { case .low: light; case .medium: moderate; case .high: hard }
    }
}

/// Lifting days, named the way splits name them; Library reads the program from these names.
enum LiftingDay: String, CaseIterable, Identifiable {
    case push = "Push", pull = "Pull", legs = "Legs", upper = "Upper", lower = "Lower"
    case fullBody = "Full body", chestBack = "Chest & back", shouldersArms = "Shoulders & arms", arms = "Arms"

    var id: String { rawValue }

    /// The day a workout's name says it was, when it's one of these.
    init?(_ workout: Workout) {
        guard let split = SplitDay(workout), let day = LiftingDay(rawValue: split.rawValue) else { return nil }
        self = day
    }

    /// "Push day", "Upper body", "Full body".
    var workoutName: String {
        switch self {
        case .push, .pull, .legs: "\(rawValue) day"
        case .upper, .lower: "\(rawValue) body"
        default: rawValue
        }
    }
}
