import SwiftUI

/// Fixes a logged workout with the same form as logging one. Calories from a watch stay as
/// they were, moving with the minutes, unless the estimate is picked instead.
struct EditWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    /// The user's latest weight; nil uses `WorkoutCalories.fallbackKg`.
    let kg: Double?
    let onSave: (WorkoutChange) async throws -> Void

    private let start: WorkoutDraft
    @State private var draft: WorkoutDraft
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(workout: Workout, kg: Double?, onSave: @escaping (WorkoutChange) async throws -> Void) {
        self.workout = workout
        self.kg = kg
        self.onSave = onSave
        let draft = WorkoutDraft(workout: workout, kg: kg ?? WorkoutCalories.fallbackKg)
        start = draft
        _draft = State(initialValue: draft)
    }

    private var change: WorkoutChange {
        draft.change(from: workout, start: start, kg: kg ?? WorkoutCalories.fallbackKg)
    }

    var body: some View {
        SheetScaffold(title: "Edit workout") {
            VStack(alignment: .leading, spacing: Space.group) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                WorkoutFields(draft: $draft, kg: kg)
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(change.isEmpty || draft.name.trimmingCharacters(in: .whitespaces).isEmpty || isSaving)
            .accessibilityIdentifier("saveEditedWorkout")
        }
    }

    private func save() {
        errorMessage = nil
        isSaving = true
        Task {
            do {
                try await onSave(change)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isSaving = false
        }
    }
}
