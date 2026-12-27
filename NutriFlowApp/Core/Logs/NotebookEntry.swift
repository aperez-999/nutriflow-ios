import Foundation

/// A notebook page as the workout it saves: how long it was, what it burned and what changed.
/// Editing keeps what the page doesn't say. A watch's calories, or a workout logged without
/// sets, keep their own number, moving with the minutes.
struct NotebookEntry {
    let page: Notebook.Page
    /// The workout being edited; nil for a new one.
    var editing: Workout?
    /// Added or taken off with the stepper.
    var extraMinutes = 0.0
    /// Active calories from the watch, when it recorded this session.
    var watchCalories: Double?
    /// Nil uses `WorkoutCalories.fallbackKg`.
    var kg: Double?

    /// Logged without sets: a run from a watch, or a quick log from before the notebook.
    var isQuickLog: Bool { editing != nil && (editing?.exercises ?? []).isEmpty }

    /// Something to save: sets or timed work, or any change to a workout that has none.
    var canSave: Bool { !page.exercises.isEmpty || (isQuickLog && page.isEmpty) }

    // MARK: Time

    private var writtenMinutes: Double { page.duration > 0 ? page.duration : editing?.duration ?? 0 }
    private var shortest: Double { writtenMinutes > 0 ? min(5, writtenMinutes) : 5 }

    /// What the stepper may add, so the time stays between five minutes and ten hours.
    var extraRange: ClosedRange<Double> { (shortest - writtenMinutes)...max(600 - writtenMinutes, 0) }

    var minutes: Double {
        let minutes = max(shortest, writtenMinutes + extraMinutes)
        // Written rounded, so an untouched time is the one that was logged.
        if let logged = editing?.duration, logged.rounded() == minutes { return logged }
        return minutes
    }

    // MARK: Calories

    /// Written on the page, else the watch's, else what was logged, else an estimate.
    var calories: (kcal: Double, source: Workout.CalorieSource?) {
        if let written = page.calories { return (written, .manual) }
        if let watchCalories { return (watchCalories.rounded(), .watch) }
        if let editing, keepsCalories(of: editing) {
            return ((editing.caloriesBurned * minutes / editing.duration).rounded(), editing.calorieSource)
        }
        return (estimate, .estimate)
    }

    private func keepsCalories(of workout: Workout) -> Bool {
        guard workout.duration > 0, workout.caloriesBurned > 0 else { return false }
        if workout.calorieSource == .watch || workout.calorieSource == .manual || workout.isFromHealth { return true }
        // Sets written onto a quick log say more than its old number did.
        return isQuickLog && (page.exercises.isEmpty || page.isCardio)
    }

    /// Timed work by its MET, and lifting by the time and the sets.
    private var estimate: Double {
        let kg = kg ?? WorkoutCalories.fallbackKg
        let timed = page.exercises.filter { $0.sets.allSatisfy { $0.reps == nil } }
        let timedMinutes = timed.flatMap(\.sets).compactMap(\.seconds).reduce(0, +) / 60
        let cardio = timed.reduce(0.0) { total, exercise in
            let seconds = exercise.sets.compactMap(\.seconds).reduce(0, +)
            return total + WorkoutCalories.fromMET(Notebook.met(for: exercise.name), minutes: seconds / 60, kg: kg)
        }
        let sets = page.setCount - timed.flatMap(\.sets).count
        let lifting = sets > 0 ? WorkoutCalories.session(minutes: max(minutes - timedMinutes, 5), sets: sets, kg: kg).kcal : 0
        return (cardio + lifting).rounded()
    }

    /// "45 min, about 260 kcal", or the number as it is when it isn't an estimate.
    var summary: String {
        let time = "\(Int(minutes.rounded())) min"
        let (kcal, source) = calories
        return switch source {
        case .watch: "\(time), \(Int(kcal)) kcal from your watch"
        case .estimate: "\(time), about \(Int(kcal)) kcal"
        case .manual, nil: "\(time), \(Int(kcal)) kcal"
        }
    }

    // MARK: Saving

    /// What is saved. `day` is the day picked, sent for an edit only when it moved.
    func change(on day: Date, calendar: Calendar = .current) -> WorkoutChange {
        let (kcal, source) = calories
        var change = WorkoutChange(duration: minutes, caloriesBurned: kcal, calorieSource: source)
        if let editing, !calendar.isDate(day, inSameDayAs: editing.date) { change.date = day }
        guard !page.exercises.isEmpty else {
            // No sets to say what kind it was or how hard: those stay as logged.
            change.workoutName = page.title
            return change
        }
        change.workoutName = page.title ?? Self.name(for: page)
        change.type = page.isCardio ? .cardio : .strength
        change.intensity = !page.isCardio && Double(page.setCount) / minutes > 0.4 ? .high : .medium
        change.exercises = page.exercises
        return change
    }

    /// A name when the page has no title: the one exercise or cardio done, else a plain one.
    static func name(for page: Notebook.Page) -> String {
        if page.isCardio || page.exercises.count == 1, let first = page.exercises.first { return first.name }
        return "Strength session"
    }
}
