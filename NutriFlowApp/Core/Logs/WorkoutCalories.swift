import Foundation

/// What a workout burned, from MET values in the Compendium of Physical Activities, × weight ×
/// hours. They are active calories, as a watch counts them: what resting would have burned
/// anyway is left out, since the food targets already count it. A lifting session counts its
/// rests, so it is measured as a whole session, not per exercise.
enum WorkoutCalories {
    /// Used when no weight is known.
    static let fallbackKg = 70.0

    static func fromMET(_ met: Double, minutes: Double, kg: Double) -> Double {
        // One MET is resting.
        max(met - 1, 0) * kg * minutes / 60
    }
}
