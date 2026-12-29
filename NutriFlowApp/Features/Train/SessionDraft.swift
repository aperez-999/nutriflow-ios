import Foundation

/// A session being logged, kept on the phone as it changes, so closing the app mid-workout
/// loses nothing. Weights are in the user's unit while editing and kilograms once saved.
struct SessionDraft: Codable, Equatable {
    static let storageKey = "workoutDraft"

    struct Set: Codable, Equatable, Identifiable {
        var id = UUID()
        var weight: Double?
        var reps: Double?
        var seconds: Double?
        /// Ticked off during a live session.
        var isDone = false

        var isEmpty: Bool { (reps ?? 0) == 0 && (seconds ?? 0) == 0 }
    }

    struct Exercise: Codable, Equatable, Identifiable {
        var id = UUID()
        var name: String
        var slug: String?
        /// Added for variety, not from last time.
        var isNew = false
        var isTimed: Bool
        var sets: [Set]
        /// What was done last time, for the line under its name and the progress at the end.
        var last: Workout.Exercise?
    }

    var name = ""
    /// When a live session started, or when one logged afterwards began.
    var start: Date
    /// True while it's being done: sets are ticked off and the clock runs.
    var isLive: Bool
    /// How long a session logged afterwards took.
    var minutes: Double = 60
    var exercises: [Exercise] = []
    /// The logged workout this edits, if any.
    var workoutID: String?

    static func live(now: Date = .now) -> SessionDraft { SessionDraft(start: now, isLive: true) }

    static func after(now: Date = .now) -> SessionDraft {
        SessionDraft(start: now.addingTimeInterval(-3600), isLive: false)
    }

    /// An existing workout, to change what was done.
    init(editing workout: Workout, history: [Workout], us: Bool = UnitSystem.current == .us) {
        self.init(start: workout.date, isLive: false)
        name = workout.workoutName ?? ""
        minutes = workout.duration
        workoutID = workout.id
        exercises = (workout.exercises ?? []).map {
            Self.exercise($0, isNew: false, last: WorkoutPlanner.lastTime($0.name, in: history, before: workout.date), us: us)
        }
    }

    init(start: Date, isLive: Bool) {
        self.start = start
        self.isLive = isLive
    }

    /// Replaces the exercises with a plan's, keeping any already added by hand.
    mutating func apply(_ plan: [WorkoutPlanner.Suggestion], history: [Workout], us: Bool = UnitSystem.current == .us) {
        let planned = plan.map {
            Self.exercise($0.exercise, isNew: $0.isNew, last: WorkoutPlanner.lastTime($0.exercise.name, in: history, before: start), us: us)
        }
        exercises = planned
    }

    /// From a saved exercise: its sets become the targets, nothing ticked yet.
    static func exercise(_ exercise: Workout.Exercise, isNew: Bool, last: Workout.Exercise?, us: Bool = UnitSystem.current == .us) -> Exercise {
        let timed = WorkoutPlanner.isTimed(exercise.name) || exercise.sets.contains { ($0.seconds ?? 0) > 0 && ($0.reps ?? 0) == 0 }
        let sets = exercise.sets.isEmpty ? [Set(), Set(), Set()] : exercise.sets.map {
            Set(weight: $0.weightKg.map { WeightUnit.shown($0, us: us) }, reps: $0.reps, seconds: $0.seconds)
        }
        return Exercise(name: exercise.name, slug: exercise.slug, isNew: isNew, isTimed: timed, sets: sets, last: last)
    }

    /// Sets with something in them; during a live session, only those ticked off.
    func doneSets(of exercise: Exercise) -> [Set] {
        exercise.sets.filter { !$0.isEmpty && (!isLive || $0.isDone) }
    }

    var setCount: Int { exercises.reduce(0) { $0 + doneSets(of: $1).count } }

    /// The set to do next, "Bench Press, set 3": the exercise's next, or the first left after it.
    func nextSet(after id: UUID) -> String? {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { return nil }
        for exercise in exercises[index...] + exercises[..<index] {
            if let set = exercise.sets.firstIndex(where: { !$0.isDone }) { return "\(exercise.name), set \(set + 1)" }
        }
        return nil
    }

    /// As saved: kilograms, and only the sets that were done.
    func saved(us: Bool = UnitSystem.current == .us) -> [Workout.Exercise] {
        exercises.compactMap { exercise in
            let sets = doneSets(of: exercise).map {
                Workout.Exercise.Set(weightKg: $0.weight.flatMap { $0 > 0 ? (WeightUnit.kilograms(from: $0, us: us) * 100).rounded() / 100 : nil },
                                     reps: exercise.isTimed ? nil : $0.reps,
                                     seconds: exercise.isTimed ? $0.seconds : nil)
            }
            return sets.isEmpty ? nil : Workout.Exercise(name: exercise.name, slug: exercise.slug, sets: sets)
        }
    }

    /// Minutes it took: the clock for a live session, otherwise what was entered.
    func duration(now: Date = .now) -> Double {
        isLive ? max(1, (now.timeIntervalSince(start) / 60).rounded()) : minutes
    }

    // MARK: Kept on the phone

    static func load(_ defaults: UserDefaults = .standard) -> SessionDraft? {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(SessionDraft.self, from: $0) }
    }

    func store(_ defaults: UserDefaults = .standard) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.storageKey)
    }

    static func clear(_ defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
