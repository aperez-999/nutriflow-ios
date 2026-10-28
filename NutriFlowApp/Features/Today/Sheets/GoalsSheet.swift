import SwiftUI

/// The training goal: sessions a week. Calorie and macro targets are set in Fuel.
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
        SheetScaffold(title: "Training goal", detail: "How many sessions a week Today counts toward.") {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                GoalStepper(flow: .train, label: "Training", unit: "sessions a week",
                            value: $goals.weeklyWorkouts, range: 0...14, step: 1)
                    .panel(padding: 16)
                Label("Calorie and macro targets are in the Fuel tab.", systemImage: "fork.knife")
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save goal") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveGoals")
            .disabled(isSaving)
        }
        .presentationDetents([.medium])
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

/// A number with a minus and plus for quick changes, that can also be typed exactly.
struct GoalStepper: View {
    let flow: Flow
    let label: String
    let unit: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int

    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.nfLabel)
                    .foregroundStyle(flow.text)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // The field is as wide as its digits: an invisible copy of the number sets
                    // the size, so the unit sits right after it.
                    Text(text.isEmpty ? "0" : text)
                        .font(.nfFigure)
                        .monospacedDigit()
                        .hidden()
                        .overlay(alignment: .leading) {
                            TextField(label, text: $text)
                                .font(.nfFigure)
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                                .keyboardType(.numberPad)
                                .focused($isTyping)
                                .accessibilityIdentifier(label)
                        }
                        .padding(.horizontal, isTyping ? 6 : 0)
                        .background(isTyping ? Color.surfaceMuted : Color.clear, in: .rect(cornerRadius: Radius.control))
                    Text(unit)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                        .fixedSize()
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
        .padding(.vertical, 6)
        .animation(.nfFast, value: isTyping)
        .sensoryFeedback(.selection, trigger: value) { _, _ in !isTyping }
        .accessibilityElement(children: .contain)
        .onAppear { text = String(value) }
        .onChange(of: value) { if !isTyping { text = String(value) } }
        .onChange(of: text) {
            // Typing is taken as it goes, kept within the range.
            if let typed = Int(text.filter(\.isNumber)) { value = min(max(typed, range.lowerBound), range.upperBound) }
        }
        .onChange(of: isTyping) { _, typing in
            if !typing { text = String(value) }
        }
    }
}
