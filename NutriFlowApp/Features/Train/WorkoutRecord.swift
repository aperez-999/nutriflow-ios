import Foundation

extension TodayStore {
    /// Saves a workout from the notebook or a live session. The same session already here
    /// (being edited, or imported from the watch) is updated, not logged twice.
    func record(_ change: WorkoutChange, date: Date, externalId: String?, replacing id: String?) async throws {
        let existing = workouts.first { $0.id == id || (externalId != nil && $0.externalId == externalId) }
        if let existing {
            try await update(existing, with: change)
        } else {
            _ = try await log(NewWorkout(date: date, type: change.type ?? .strength, workoutName: change.workoutName ?? "Workout",
                                         duration: change.duration ?? 0, caloriesBurned: change.caloriesBurned ?? 0,
                                         intensity: change.intensity ?? .medium, externalId: externalId,
                                         exercises: change.exercises, calorieSource: change.calorieSource))
        }
    }
}
