import SwiftUI

/// The morning check-in. As the answers change, the verdict they lead to updates live,
/// computed by the same formula the website uses. With Apple Health, sleep is already
/// filled in and the heart numbers count too, so checking in is two taps.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isUpdate: Bool
    var health: HealthReading?
    /// The readiness today would have with this check-in.
    let preview: (CheckIn) -> Readiness
    let onSave: (CheckIn) async throws -> Void

    @State private var draft: CheckIn
    @State private var measured: HealthSignals?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(checkIn: CheckIn, isUpdate: Bool, health: HealthReading? = nil,
         preview: @escaping (CheckIn) -> Readiness, onSave: @escaping (CheckIn) async throws -> Void) {
        _draft = State(initialValue: checkIn)
        self.isUpdate = isUpdate
        self.health = health
        self.preview = preview
        self.onSave = onSave
    }

    var body: some View {
        let readiness = preview(draft)
        SheetScaffold(title: "Morning check-in", detail: "Twenty seconds. It moves today’s verdict.") {
            VStack(alignment: .leading, spacing: 24) {
                VerdictPreview(readiness: readiness)

                if let summary = measured?.summary {
                    MeasuredNote(summary: summary)
                        .transition(.nfArrive)
                }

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
                            .contentTransition(.numericText(value: draft.sleepHours))
                    }
                    Slider(value: $draft.sleepHours, in: CheckIn.sleepRange, step: 0.5)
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
                        .contentTransition(.numericText(value: Double(draft.waterCups)))
                        .frame(minWidth: 76)
                    StepButton(systemImage: "plus", label: "One more cup of water", isEnabled: draft.waterCups < 20) {
                        draft.waterCups += 1
                    }
                }
                .sensoryFeedback(.selection, trigger: draft.waterCups)
            }
            .animation(.nfBase, value: draft)
            .animation(.nfBase, value: measured)
            .errorFeedback(errorMessage)
            .task { await readHealth() }
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text(isUpdate ? "Update check-in" : "Save check-in") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveCheckIn")
            .disabled(isSaving)
        }
    }

    /// A new check-in takes last night's sleep from Health; an edit keeps the sleep the
    /// person set. Either way the heart numbers are the latest.
    private func readHealth() async {
        guard let health else { return }
        let signals = await health.signals(now: .now)
        guard !signals.isEmpty else { return }
        measured = signals
        draft = signals.applied(to: draft, keepingSleep: isUpdate)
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

/// What Apple Health measured, in a line: "7 h 20 min asleep. HRV 12% under your usual."
private struct MeasuredNote: View {
    let summary: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "heart.fill")
                .font(.footnote)
                .foregroundStyle(Flow.recover.solid)
            VStack(alignment: .leading, spacing: 2) {
                Text("From Apple Health")
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                Text(summary)
                    .font(.nfBody)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("measuredNote")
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
