import SwiftUI

/// Log a workout the way people train: a lifting day as one session (Push, Pull, Legs...) with
/// its length and effort; cardio by machine, with speed and incline where they matter; or
/// anything else (see `WorkoutFields`). "Same again" repeats the last session of the same kind.
struct LogWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// The user's latest weight; nil uses `WorkoutCalories.fallbackKg`.
    let kg: Double?
    /// Past workouts, newest first.
    var history: [Workout] = []
    /// Reads a described workout; nil hides "Describe it".
    var estimate: ((String) async throws -> WorkoutEstimate)?
    let onSave: (NewWorkout) async throws -> Void
    /// Switches to logging each exercise and set; nil hides it.
    var onSetBySet: (() -> Void)?

    @State private var draft = WorkoutDraft()
    @State private var day = Date.now
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var describing = false
    @State private var description = ""
    @State private var isEstimating = false

    private var canSave: Bool {
        !draft.name.trimmingCharacters(in: .whitespaces).isEmpty && !isSaving
    }

    var body: some View {
        SheetScaffold(title: "Log a workout", detail: nil) {
            VStack(alignment: .leading, spacing: Space.group) {
                HStack(spacing: 8) {
                    DayChip(day: $day)
                    Spacer(minLength: 0)
                    if estimate != nil && !describing {
                        Button { describing = true } label: {
                            Label("Describe it", systemImage: "text.bubble")
                                .nfFont(.label)
                                .foregroundStyle(Flow.train.text)
                                .frame(minHeight: 36)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("describeWorkoutToggle")
                    }
                }
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if describing { describeRow }
                WorkoutFields(draft: $draft, kg: kg, history: history)
                if let onSetBySet {
                    Button("Log each exercise and set instead", action: onSetBySet)
                        .nfFont(.label)
                        .foregroundStyle(Flow.train.text)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("logSetBySet")
                }
            }
            .animation(.nfExpand, value: describing)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Log workout") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveWorkout")
            .disabled(!canSave)
        }
    }

    /// "Describe it": a sentence the AI reads into the fields, which stay editable.
    private var describeRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            FormField(label: "Describe it") {
                TextField("Describe it", text: $description, prompt: .placeholder("45 min push day, heavy"), axis: .vertical)
                    .lineLimit(1...3)
                    .submitLabel(.done)
                    .onSubmit(runEstimate)
                    .accessibilityIdentifier("describeWorkout")
            }
            HStack(spacing: 16) {
                Button(action: runEstimate) {
                    if isEstimating { ProgressView().controlSize(.small) } else { Text("Estimate") }
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(description.trimmingCharacters(in: .whitespaces).count < 3 || isEstimating)
                .accessibilityIdentifier("estimateWorkout")
                Button("Cancel") { describing = false }
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
            }
        }
        .transition(.nfArrive)
    }

    private func runEstimate() {
        let text = description.trimmingCharacters(in: .whitespaces)
        guard let estimate, text.count >= 3, !isEstimating else { return }
        isEstimating = true
        errorMessage = nil
        Task {
            do {
                draft.apply(try await estimate(text).workout)
                describing = false
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isEstimating = false
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        let workout = draft.newWorkout(on: day, kg: kg ?? WorkoutCalories.fallbackKg)
        Task {
            do {
                try await onSave(workout)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}
