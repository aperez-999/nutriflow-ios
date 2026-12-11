import Foundation

/// What to do in a session called "Push day": the exercises from the last push day, with the
/// weights used, and one or two from the library you haven't done lately, so the muscles get
/// something new now and then.
enum WorkoutPlanner {
    /// An exercise to do, with what was done last time.
    struct Suggestion: Equatable, Identifiable {
        var exercise: Workout.Exercise
        /// Picked for variety: not in the last session of this kind, nor done in three weeks.
        var isNew = false
        var id: String { exercise.id }
    }

    /// How many library exercises to add for variety when there's a session to repeat.
    static let newPerSession = 2
    /// How many to start a first session of a kind with.
    static let firstSession = 5

    /// The muscles a kind of session trains, as the library names them.
    static func muscles(for split: SplitDay) -> Set<String> {
        let push: Set = ["chest", "shoulders", "triceps"]
        let pull: Set = ["lats", "upperBack", "biceps", "traps"]
        let legs: Set = ["quads", "hamstrings", "glutes", "calves", "adductors"]
        let core: Set = ["abs", "obliques", "lowerBack"]
        return switch split {
        case .push: push
        case .pull: pull
        case .legs, .lower: legs
        case .upper: push.union(pull)
        case .fullBody: push.union(pull).union(legs).union(core)
        case .chestBack: ["chest", "lats", "upperBack"]
        case .shouldersArms: ["shoulders", "biceps", "triceps", "forearms"]
        case .chest: ["chest"]
        case .back: ["lats", "upperBack", "lowerBack"]
        case .shoulders: ["shoulders", "traps"]
        case .arms: ["biceps", "triceps", "forearms"]
        case .core: core
        case .cardio: []
        }
    }

    /// The session's exercises: the last one like it, then something new. Empty when the name
    /// says nothing and there's nothing to repeat, so you add your own.
    static func plan(named name: String, history: [Workout], library: [LibraryExercise], now: Date = .now) -> [Suggestion] {
        let split = SplitDay(name: name)
        let key = name.trimmingCharacters(in: .whitespaces).lowercased()
        let previous = history
            .filter { !($0.exercises ?? []).isEmpty && $0.date <= now }
            .sorted { $0.date > $1.date }
            .first { workout in
                (workout.workoutName ?? "").trimmingCharacters(in: .whitespaces).lowercased() == key
                    || (split != nil && SplitDay(workout) == split)
            }
        var plan = (previous?.exercises ?? []).map { Suggestion(exercise: $0) }

        guard let split, split != .cardio else { return plan }
        let muscles = muscles(for: split)
        let threeWeeksAgo = Calendar.current.date(byAdding: .day, value: -21, to: now) ?? now
        let recent = Set(history.filter { $0.date >= threeWeeksAgo }
            .flatMap { $0.exercises ?? [] }.map { $0.name.lowercased() })
        let inPlan = Set(plan.map { $0.exercise.name.lowercased() })
        // Fresh ones first, each for a muscle the plan covers least, taking turns week to week
        // so the same two don't always come up.
        let week = Calendar.current.component(.weekOfYear, from: now)
        var candidates = library.filter {
            !Set($0.primary).isDisjoint(with: muscles) && !inPlan.contains($0.name.lowercased())
                && !Self.isCardio($0)
        }
        if !candidates.isEmpty {
            let shift = week % candidates.count
            candidates = Array(candidates[shift...] + candidates[..<shift])
        }
        candidates.sort { !recent.contains($0.name.lowercased()) && recent.contains($1.name.lowercased()) }

        var covered = Dictionary(grouping: plan.compactMap { suggestion in
            library.first { $0.name.lowercased() == suggestion.exercise.name.lowercased() }?.primary.first
        }, by: { $0 }).mapValues(\.count)
        let wanted = plan.isEmpty ? firstSession : newPerSession
        var added: [Suggestion] = []
        while added.count < wanted, !candidates.isEmpty {
            // The candidate whose main muscle has the fewest exercises so far.
            let index = candidates.indices.min { a, b in
                (covered[candidates[a].primary.first ?? ""] ?? 0) < (covered[candidates[b].primary.first ?? ""] ?? 0)
            }!
            let pick = candidates.remove(at: index)
            covered[pick.primary.first ?? "", default: 0] += 1
            let fresh = !recent.contains(pick.name.lowercased())
            added.append(Suggestion(exercise: Workout.Exercise(name: pick.name, slug: pick.slug, sets: starterSets(for: pick)),
                                    isNew: !plan.isEmpty && fresh))
        }
        plan += added
        // What was done last time fills in each one, wherever it was done.
        return plan.map { suggestion in
            var suggestion = suggestion
            if let last = lastTime(suggestion.exercise.name, in: history, before: now) {
                suggestion.exercise.sets = last.sets
            }
            return suggestion
        }
    }

    /// The last time this exercise was done, before `date`.
    static func lastTime(_ name: String, in history: [Workout], before date: Date = .now) -> Workout.Exercise? {
        let key = name.lowercased()
        return history
            .filter { $0.date < date }
            .sorted { $0.date > $1.date }
            .lazy
            .compactMap { $0.exercises?.first { $0.name.lowercased() == key } }
            .first
    }

    /// Three empty sets, timed for a hold or a carry.
    static func starterSets(for exercise: LibraryExercise) -> [Workout.Exercise.Set] {
        Array(repeating: isTimed(exercise.name) ? Workout.Exercise.Set(seconds: 30) : Workout.Exercise.Set(), count: 3)
    }

    /// Held or carried for time rather than counted in reps.
    static func isTimed(_ name: String) -> Bool {
        let name = name.lowercased()
        return ["plank", "carry", "hold", "flow", "intervals", "dead hang", "wall sit"].contains { name.contains($0) }
    }

    private static func isCardio(_ exercise: LibraryExercise) -> Bool {
        let name = exercise.name.lowercased()
        return name.contains("rowing machine") || name.contains("jump rope") || name.contains("mobility")
    }
}

/// How a set compares with last time, in a few words ("5 kg more", "2 more reps").
enum WorkoutProgress {
    /// The heaviest set, then the most reps at that weight.
    static func best(_ exercise: Workout.Exercise) -> Workout.Exercise.Set? {
        exercise.sets.filter { !$0.isEmpty }.max { a, b in
            (a.weightKg ?? 0, a.reps ?? 0, a.seconds ?? 0) < (b.weightKg ?? 0, b.reps ?? 0, b.seconds ?? 0)
        }
    }

    /// Nil when it's the first time or nothing moved.
    static func change(_ now: Workout.Exercise, since last: Workout.Exercise?, us: Bool = UnitSystem.current == .us) -> String? {
        guard let last, let after = best(now), let before = best(last) else { return nil }
        let weight = (after.weightKg ?? 0) - (before.weightKg ?? 0)
        if abs(weight) >= 0.5 {
            let amount = WeightUnit.text(abs(weight), us: us)
            return weight > 0 ? "\(amount) more than last time" : "\(amount) less than last time"
        }
        let reps = Int(((after.reps ?? 0) - (before.reps ?? 0)).rounded())
        if reps != 0 {
            return reps > 0 ? "\(reps) more \(reps == 1 ? "rep" : "reps") than last time" : "\(-reps) fewer \(reps == -1 ? "rep" : "reps") than last time"
        }
        let seconds = Int(((after.seconds ?? 0) - (before.seconds ?? 0)).rounded())
        if seconds != 0 {
            return seconds > 0 ? "\(seconds) s longer than last time" : "\(-seconds) s shorter than last time"
        }
        return nil
    }
}

// Weights in a session: the number in the user's unit, rounded to a half, as typed in sets.
extension WeightUnit {
    static func symbol(us: Bool = UnitSystem.current == .us) -> String { us ? "lb" : "kg" }

    static func shown(_ kg: Double, us: Bool = UnitSystem.current == .us) -> Double {
        ((us ? kg * poundsPerKilogram : kg) * 2).rounded() / 2
    }

    static func kilograms(from shown: Double, us: Bool) -> Double {
        kilograms(from: shown, system: us ? .us : .metric)
    }

    static func text(_ kg: Double, us: Bool = UnitSystem.current == .us) -> String {
        "\(shown(kg, us: us).fieldText) \(symbol(us: us))"
    }

    /// "60 kg × 8, 8, 6", or "30 s, 30 s" for holds, or "12, 10" for bodyweight reps.
    static func summary(_ sets: [Workout.Exercise.Set], us: Bool = UnitSystem.current == .us) -> String? {
        let done = sets.filter { !$0.isEmpty }
        guard !done.isEmpty else { return nil }
        if done.allSatisfy({ ($0.seconds ?? 0) > 0 && ($0.reps ?? 0) == 0 }) {
            return done.map { "\(Int($0.seconds ?? 0)) s" }.joined(separator: ", ")
        }
        let reps = done.map { String(Int(($0.reps ?? 0).rounded())) }.joined(separator: ", ")
        guard let top = done.compactMap(\.weightKg).max(), top > 0 else { return reps }
        return "\(text(top, us: us)) × \(reps)"
    }
}

// A session logged set by set: how dense the work was decides where it sits in the
// Compendium's lifting range, instead of a picked effort.
extension WorkoutCalories {
    struct Estimate: Equatable {
        let kcal: Double
        /// A fair range around it, since an estimate can't see heart rate.
        let low: Double
        let high: Double
    }

    /// Lifting runs from MET 3 (long rests) to 6 (dense work); sets an hour place it, about
    /// 20 an hour landing near 4. Without sets it's a moderate 3.5.
    static func session(minutes: Double, sets: Int, kg: Double?) -> Estimate {
        let hours = max(minutes, 0) / 60
        let perHour = hours > 0 ? Double(sets) / hours : 0
        let met = sets == 0 ? 3.5 : min(6, max(3, 3 + perHour * 0.05))
        let kcal = fromMET(met, minutes: minutes, kg: kg ?? fallbackKg)
        func five(_ value: Double) -> Double { (value / 5).rounded() * 5 }
        return Estimate(kcal: five(kcal), low: five(kcal * 0.85), high: five(kcal * 1.15))
    }
}
