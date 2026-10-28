import SwiftUI

/// Log a workout: search exercises or name your own, then how long and how hard.
/// Calories are estimated from the exercise until you type your own.
struct LogWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let search: (String) async throws -> SearchResults<ExerciseResult>
    let onSave: (NewWorkout) async throws -> Void

    private static let quickDurations = [15, 30, 45, 60, 90]

    @State private var name = ""
    @State private var type = Workout.Kind.strength
    @State private var duration = 45
    @State private var intensity = Workout.Intensity.medium
    @State private var calories = ""
    /// Per minute, from the picked exercise; drives the estimate until calories are typed.
    @State private var caloriesPerMinute: Double?
    @State private var day = Date.now
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        duration > 0 && !isSaving
    }

    var body: some View {
        SheetScaffold(title: "Log a workout", detail: "What you did, how long and how hard.") {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    MenuChip(label: "Type", options: Workout.Kind.allCases, selection: $type, title: \.rawValue)
                        .accessibilityIdentifier("workoutType")
                    DayChip(day: $day)
                    Spacer(minLength: 0)
                }

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                SearchPicker(
                    label: "Exercise",
                    prompt: "Search exercises, e.g. squat",
                    text: $name,
                    search: search,
                    name: \.name
                ) { exercise in
                    ExerciseResultRow(exercise: exercise)
                } onPick: { exercise in
                    type = exercise.type
                    intensity = exercise.intensity
                    caloriesPerMinute = exercise.caloriesPerMinute
                    estimateCalories()
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Duration")
                            .font(.nfLabel)
                            .foregroundStyle(.ink)
                        Spacer()
                        StepButton(systemImage: "minus", label: "Five minutes less", isEnabled: duration > 5) {
                            duration -= 5
                        }
                        Text("\(duration) min")
                            .font(.nfHeadline)
                            .foregroundStyle(.ink)
                            .contentTransition(.numericText(value: Double(duration)))
                            .frame(minWidth: 72)
                        StepButton(systemImage: "plus", label: "Five minutes more", isEnabled: duration < 600) {
                            duration += 5
                        }
                    }
                    HStack(spacing: 8) {
                        ForEach(Self.quickDurations, id: \.self) { minutes in
                            Button("\(minutes)") { duration = minutes }
                                .font(.nfLabel)
                                .foregroundStyle(duration == minutes ? Color.onInk : Color.ink)
                                .frame(maxWidth: .infinity, minHeight: 36)
                                .background(duration == minutes ? Color.ink : Color.surface, in: .capsule)
                                .overlay(Capsule().strokeBorder(.border))
                                .buttonStyle(.plain)
                                .accessibilityLabel("\(minutes) minutes")
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: duration)

                ChoiceBar(label: "Intensity", options: Workout.Intensity.allCases, selection: $intensity, flow: .train)

                NumberField(label: "Calories burned", unit: "kcal", text: $calories, allowsDecimals: false, identifier: "caloriesBurned")
            }
            .animation(.nfFast, value: duration)
            .errorFeedback(errorMessage)
            .onChange(of: duration) { estimateCalories() }
            .onChange(of: calories) { _, new in
                // Typing your own number stops the estimate from overwriting it.
                if new != estimate { caloriesPerMinute = nil }
            }
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Log workout") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveWorkout")
            .disabled(!canSave)
        }
    }

    private var estimate: String? {
        caloriesPerMinute.map { (($0 * Double(duration)).rounded()).fieldText }
    }

    private func estimateCalories() {
        if let estimate { calories = estimate }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        let workout = NewWorkout(
            date: DayKey(day).storedDate(),
            type: type,
            workoutName: name.trimmingCharacters(in: .whitespaces),
            duration: Double(duration),
            caloriesBurned: calories.number ?? 0,
            intensity: intensity
        )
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

private struct ExerciseResultRow: View {
    let exercise: ExerciseResult

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text([exercise.type.rawValue, exercise.target?.capitalized ?? ""].filter { !$0.isEmpty }.joined(separator: ", "))
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(exercise.intensity.rawValue)
                .font(.nfCaption)
                .foregroundStyle(Flow.train.text)
        }
    }
}
