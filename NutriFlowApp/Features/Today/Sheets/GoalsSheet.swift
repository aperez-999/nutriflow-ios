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
        SheetScaffold(title: "Training goal", detail: nil) {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                GoalStepper(flow: .train, label: "Training", unit: "sessions a week",
                            value: $goals.weeklyWorkouts, range: 0...14, step: 1)
                    .panel()
                Label("Calorie and macro targets are in the Fuel tab.", systemImage: "fork.knife")
                    .nfFont(.caption)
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
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    private let allowsDecimals: Bool

    @State private var text = ""
    @FocusState private var isTyping: Bool

    init(flow: Flow, label: String, unit: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int) {
        self.init(flow: flow, label: label, unit: unit,
                  value: Binding { Double(value.wrappedValue) } set: { value.wrappedValue = Int($0.rounded()) },
                  range: Double(range.lowerBound)...Double(range.upperBound), step: Double(step), allowsDecimals: false)
    }

    /// For a number kept to a tenth, like body weight.
    init(flow: Flow, label: String, unit: String, decimal: Binding<Double>, range: ClosedRange<Double>, step: Double) {
        self.init(flow: flow, label: label, unit: unit, value: decimal, range: range, step: step, allowsDecimals: true)
    }

    private init(flow: Flow, label: String, unit: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double,
                 allowsDecimals: Bool) {
        self.flow = flow
        self.label = label
        self.unit = unit
        _value = value
        self.range = range
        self.step = step
        self.allowsDecimals = allowsDecimals
    }

    private var typed: Double? {
        allowsDecimals ? text.number.map { ($0 * 10).rounded() / 10 } : Double(text.filter(\.isNumber))
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .nfFont(.label)
                    .foregroundStyle(flow.text)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    // The field is as wide as its digits: an invisible copy of the number sets
                    // the size, so the unit sits right after it.
                    Text(text.isEmpty ? "0" : text)
                        .nfFont(.figure)
                        .monospacedDigit()
                        .hidden()
                        .overlay(alignment: .leading) {
                            TextField(label, text: $text)
                                .nfFont(.figure)
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                                .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                                .focused($isTyping)
                                .accessibilityIdentifier(label)
                        }
                        .padding(.horizontal, isTyping ? 6 : 0)
                        .background(isTyping ? Color.surfaceMuted : Color.clear, in: .rect(cornerRadius: Radius.control))
                    Text(unit)
                        .nfFont(.caption)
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
        .onAppear { text = value.fieldText }
        .onChange(of: value) { if !isTyping { text = value.fieldText } }
        .onChange(of: text) {
            // Typing is taken as it goes, kept within the range. Showing the number isn't typing,
            // so opening a sheet never changes what's in it.
            if isTyping, let typed { value = min(max(typed, range.lowerBound), range.upperBound) }
        }
        .onChange(of: isTyping) { _, typing in
            if !typing { text = value.fieldText }
        }
    }
}
