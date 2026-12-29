import Foundation

/// How long to rest after a set, from the lift and the reps just done. When the lift's name says
/// nothing, the day does ("Legs"). Over a minute always, since shorter costs muscle; two minutes
/// or so for lifts that use a lot of it, and three after a heavy set.
struct RestAdvice: Equatable {
    let seconds: Int
    /// Why, in a few words, under the countdown.
    let reason: String

    private enum Lift { case big, compound, small, core }

    static func after(_ exercise: String?, reps: Double?, day: String?, library: [LibraryExercise] = []) -> RestAdvice {
        let split = SplitDay(name: day)
        guard let lift = exercise.flatMap({ lift($0, library: library) }) else {
            guard let split else { return RestAdvice(seconds: 90, reason: "Suggested rest") }
            let seconds = switch split {
            case .legs, .lower, .fullBody, .back: 120
            case .core, .cardio: 60
            default: 90
            }
            return RestAdvice(seconds: seconds, reason: "For a \(split.dayName) day")
        }
        // Without reps, a middling set.
        let reps = reps.flatMap { $0 > 0 ? $0 : nil } ?? 10
        switch lift {
        case .core: return RestAdvice(seconds: 60, reason: "For core work")
        case .small: return RestAdvice(seconds: reps > 12 ? 60 : 90, reason: "For a smaller lift")
        case .big, .compound:
            if reps <= 5 { return RestAdvice(seconds: 180, reason: "After a heavy set") }
            let base = reps > 12 ? 90 : 120
            return lift == .big ? RestAdvice(seconds: base + 30, reason: "For a big lift")
                                : RestAdvice(seconds: base, reason: "For a compound lift")
        }
    }

    /// Nil when neither the name nor the library says.
    private static func lift(_ name: String, library: [LibraryExercise]) -> Lift? {
        let lowered = name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { lowered.contains($0) } }
        if WorkoutPlanner.isTimed(name) || has("crunch", "sit-up", "situp", "leg raise", "knee raise", "dead bug", "pallof", "climber", "ab wheel", "russian twist") {
            return .core
        }
        if has("curl", "raise", "fly", "flies", "extension", "pushdown", "kickback", "shrug", "face pull", "pullover", "pec deck", "crossover") {
            return .small
        }
        if has("squat", "deadlift", "leg press", "hip thrust", "lunge", "power clean") { return .big }
        if has("press", "row", "pull-up", "pullup", "chin-up", "pulldown", "dip", "push-up", "pushup", "swing", "bridge", "step-up") {
            return .compound
        }
        guard let known = library.first(where: { $0.name.lowercased() == lowered }) else { return nil }
        return known.primary.count + known.secondary.count >= 3 ? .compound : .small
    }
}

private extension SplitDay {
    /// As said before "day": "leg", "push", "full body".
    var dayName: String {
        switch self {
        case .legs: "leg"
        case .arms: "arm"
        case .shoulders: "shoulder"
        case .chestBack: "chest and back"
        case .shouldersArms: "shoulder and arm"
        case .upper, .lower: "\(rawValue.lowercased()) body"
        default: rawValue.lowercased()
        }
    }
}
