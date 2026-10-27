import SwiftUI

/// Daily calories and protein, and sessions a week: what Today measures against.
struct GoalsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (User.Goals) async throws -> Void

    @State private var goals: User.Goals
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(goals: User.Goals, onSave: @escaping (User.Goals) async throws -> Void) {
        _goals = State(initialValue: goals)
        self.onSave = onSave
    }

    var body: some View {
        SheetScaffold(title: "Your goals", detail: "What Today measures you against. Change them any time.") {
            VStack(alignment: .leading, spacing: 0) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                        .padding(.bottom, 16)
                }
                GoalStepper(flow: .fuel, label: "Calories", unit: "a day", value: $goals.dailyCalories, range: 800...6000, step: 50)
                Divider().overlay(Color.border)
                GoalStepper(flow: .fuel, label: "Protein", unit: "g a day", value: $goals.dailyProtein, range: 20...400, step: 5)
                Divider().overlay(Color.border)
                GoalStepper(flow: .train, label: "Training", unit: "sessions a week", value: $goals.weeklyWorkouts, range: 0...14, step: 1)
            }
            .panel(padding: 16)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save goals") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveGoals")
            .disabled(isSaving)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(goals)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

private struct GoalStepper: View {
    let flow: Flow
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.nfLabel)
                    .foregroundStyle(flow.text)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(value, format: .number)
                        .font(.nfFigure)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(value)))
                    Text(unit)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
            }
            Spacer()
            StepButton(systemImage: "minus", label: "Less \(label.lowercased())", isEnabled: value > range.lowerBound) {
                value = max(range.lowerBound, value - step)
            }
            StepButton(systemImage: "plus", label: "More \(label.lowercased())", isEnabled: value < range.upperBound) {
                value = min(range.upperBound, value + step)
            }
        }
        .padding(.vertical, 12)
        .animation(.nfFast, value: value)
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .contain)
    }
}
