import SwiftUI

/// The morning check-in. As the answers change, the verdict they lead to updates live,
/// computed by the same formula the website uses.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isUpdate: Bool
    /// The readiness today would have with this check-in.
    let preview: (CheckIn) -> Readiness
    let onSave: (CheckIn) async throws -> Void

    @State private var draft: CheckIn
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(checkIn: CheckIn, isUpdate: Bool, preview: @escaping (CheckIn) -> Readiness, onSave: @escaping (CheckIn) async throws -> Void) {
        _draft = State(initialValue: checkIn)
        self.isUpdate = isUpdate
        self.preview = preview
        self.onSave = onSave
    }

    var body: some View {
        let readiness = preview(draft)
        SheetScaffold(title: "Morning check-in", detail: "Twenty seconds. It moves today’s verdict.") {
            VStack(alignment: .leading, spacing: 24) {
                VerdictPreview(readiness: readiness)

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Sleep last night")
                            .font(.nfLabel)
                            .foregroundStyle(.ink)
                        Spacer()
                        Text("\(draft.sleepHours.fieldText) h")
                            .font(.nfHeadline)
                            .foregroundStyle(Flow.recover.text)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: draft.sleepHours))
                    }
                    Slider(value: $draft.sleepHours, in: 3...12, step: 0.5)
                        .tint(.recover)
                        .accessibilityLabel("Sleep last night")
                        .accessibilityValue("\(draft.sleepHours.fieldText) hours")
                        .sensoryFeedback(.selection, trigger: draft.sleepHours)
                }

                ChoiceBar(rating: "Energy", selection: $draft.energy, flow: .recover, low: "drained", high: "charged")
                ChoiceBar(rating: "Soreness", selection: $draft.soreness, flow: .recover, low: "none", high: "very sore")

                HStack {
                    Text("Water so far")
                        .font(.nfLabel)
                        .foregroundStyle(.ink)
                    Spacer()
                    StepButton(systemImage: "minus", label: "One less cup of water", isEnabled: draft.waterCups > 0) {
                        draft.waterCups -= 1
                    }
                    Text("\(draft.waterCups) cups")
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(draft.waterCups)))
                        .frame(minWidth: 76)
                    StepButton(systemImage: "plus", label: "One more cup of water", isEnabled: draft.waterCups < 20) {
                        draft.waterCups += 1
                    }
                }
                .sensoryFeedback(.selection, trigger: draft.waterCups)
            }
            .animation(.nfBase, value: draft)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text(isUpdate ? "Update check-in" : "Save check-in") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveCheckIn")
            .disabled(isSaving)
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(draft)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// "With this check-in: Push day, 78", updating as the answers change.
private struct VerdictPreview: View {
    let readiness: Readiness

    var body: some View {
        HStack(spacing: 16) {
            ScoreRing(score: readiness.score, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text("With this check-in")
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                Text("\(readiness.level.verdict).")
                    .font(.nfTitle)
                    .foregroundStyle(readiness.level.flow.text)
                    .contentTransition(.opacity)
                    .id(readiness.level)
                    .transition(.nfArrive)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(readiness.level.flow.subtle, in: .rect(cornerRadius: Radius.panel))
        .animation(.nfBase, value: readiness.level)
        .accessibilityElement(children: .combine)
    }
}
