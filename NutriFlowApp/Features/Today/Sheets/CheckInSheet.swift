import SwiftUI

/// The check-in, all taps: how you feel, the time there is, anything sore, and last night's
/// sleep (from Apple Health when it's connected). The top shows the plan the answers make, live.
/// Water is on Today, and a weight Apple Health has for today is kept without asking.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isUpdate: Bool
    var health: HealthReading?
    /// The plan a check-in makes, for the preview.
    let plan: (CheckIn) -> DayPlan
    let onSave: (CheckIn) async throws -> Void
    /// Today's weight, if already logged.
    var savedWeightKg: Double?
    /// Saves a weight in kilograms from Apple Health.
    var onSaveWeight: ((Double) async throws -> Void)?

    @State private var draft: CheckIn
    @State private var measured: HealthSignals?
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// Sleep from Health shows as a line; Change brings back the stepper.
    @State private var editsSleep = false

    init(checkIn: CheckIn, isUpdate: Bool, health: HealthReading? = nil,
         plan: @escaping (CheckIn) -> DayPlan, onSave: @escaping (CheckIn) async throws -> Void,
         savedWeightKg: Double? = nil, onSaveWeight: ((Double) async throws -> Void)? = nil) {
        var start = checkIn
        // Older check-ins said soreness as a number; asked again, they start from nothing sore.
        if start.soreAreas == nil {
            start.soreAreas = []
            start.soreness = CheckIn.soreness(for: [])
        }
        // The time shows 45 min until another is picked, and that is what's saved.
        start.minutesAvailable = start.minutesAvailable ?? TrainingTime.medium.rawValue
        _draft = State(initialValue: start)
        self.isUpdate = isUpdate
        self.health = health
        self.plan = plan
        self.onSave = onSave
        self.savedWeightKg = savedWeightKg
        self.onSaveWeight = onSaveWeight
    }

    var body: some View {
        SheetScaffold(title: isUpdate ? "Your check-in" : "Check in", detail: nil) {
            VStack(alignment: .leading, spacing: 28) {
                PlanPreview(plan: plan(draft))

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                ChoiceBar(label: "How do you feel?", options: EnergyChoice.allCases, selection: energy,
                          title: \.feeling, flow: .recover)
                    .accessibilityIdentifier("checkInEnergy")
                ChoiceBar(label: "Time to train", options: TrainingTime.allCases, selection: time, title: \.title, flow: .recover)
                    .accessibilityIdentifier("checkInTime")
                soreAreas
                sleep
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

    private var energy: Binding<EnergyChoice> {
        Binding { EnergyChoice(rating: draft.energy) } set: { draft.energy = $0.rating }
    }

    private var time: Binding<TrainingTime> {
        Binding { TrainingTime(minutes: draft.minutesAvailable) } set: { draft.minutesAvailable = $0.rawValue }
    }

    /// Where it's sore: tap any that are; None clears them.
    private var soreAreas: some View {
        let sore = Set(draft.soreAreas ?? [])
        return VStack(alignment: .leading, spacing: 10) {
            Text("Anything sore?")
                .nfFont(.label)
                .foregroundStyle(.ink)
            FlowLayout(spacing: 8) {
                AreaChip(title: "No", isOn: sore.isEmpty) { setSore([]) }
                    .accessibilityIdentifier("sore-none")
                ForEach(BodyArea.allCases) { area in
                    AreaChip(title: area.title, isOn: sore.contains(area)) {
                        var next = sore
                        if next.contains(area) { next.remove(area) } else { next.insert(area) }
                        setSore(next)
                    }
                    .accessibilityIdentifier("sore-\(area.rawValue)")
                }
            }
        }
        .sensoryFeedback(.selection, trigger: draft.soreAreas)
    }

    private func setSore(_ areas: Set<BodyArea>) {
        let ordered = BodyArea.allCases.filter(areas.contains)
        draft.soreAreas = ordered
        draft.soreness = CheckIn.soreness(for: ordered)
    }

    /// Last night's sleep: Health's reading as a line, or − and + by half an hour.
    private var sleep: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("Sleep last night")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                Spacer()
                if measured?.summary == nil || editsSleep {
                    StepButton(systemImage: "minus", label: "Less sleep", isEnabled: draft.sleepHours > CheckIn.sleepRange.lowerBound) {
                        draft.sleepHours = max(draft.sleepHours - 0.5, CheckIn.sleepRange.lowerBound)
                    }
                    .accessibilityIdentifier("sleepLess")
                }
                Text("\(draft.sleepHours.fieldText) h")
                    .nfFont(.headline)
                    .foregroundStyle(Flow.recover.text)
                    .monospacedDigit()
                    .frame(minWidth: 44)
                    .contentTransition(.numericText(value: draft.sleepHours))
                    .accessibilityIdentifier("sleepHours")
                if measured?.summary == nil || editsSleep {
                    StepButton(systemImage: "plus", label: "More sleep", isEnabled: draft.sleepHours < CheckIn.sleepRange.upperBound) {
                        draft.sleepHours = min(draft.sleepHours + 0.5, CheckIn.sleepRange.upperBound)
                    }
                    .accessibilityIdentifier("sleepMore")
                }
            }
            .sensoryFeedback(.selection, trigger: draft.sleepHours)
            if let summary = measured?.summary, !editsSleep {
                HStack(alignment: .firstTextBaseline) {
                    MeasuredNote(summary: summary)
                    Spacer(minLength: 8)
                    Button("Change") { withAnimation(.nfExpand) { editsSleep = true } }
                        .nfFont(.label)
                        .foregroundStyle(.tint)
                }
                .transition(.nfArrive)
            }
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

    /// Today's weight from Apple Health, when there's none saved for today yet.
    private func saveHealthWeight() async {
        guard let onSaveWeight, savedWeightKg == nil, let kg = measured?.weightKg, (25...350).contains(kg) else { return }
        try? await onSaveWeight(kg)
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        let checkIn = draft
        Task {
            do {
                try await onSave(checkIn)
                await saveHealthWeight()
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
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "heart.fill")
                .font(.footnote)
                .foregroundStyle(Flow.recover.solid)
            Text(summary)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("From Apple Health: \(summary)")
        .accessibilityIdentifier("measuredNote")
    }
}

/// What this check-in makes of today, live: the session, and what it leaves alone.
private struct PlanPreview: View {
    let plan: DayPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(plan.session)
                .nfFont(.title)
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
                .accessibilityIdentifier("planSession")
            Text(plan.detail)
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
                .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("checkInEffects")
        .animation(.nfBase, value: plan)
    }
}

/// One area in the soreness list, on or off.
private struct AreaChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .nfFont(.label)
                .foregroundStyle(isOn ? Flow.recover.text : .ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(isOn ? AnyShapeStyle(Flow.recover.subtle) : AnyShapeStyle(.themeSurface), in: .capsule)
                .overlay(Capsule().strokeBorder(isOn ? Flow.recover.solid.opacity(0.4) : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
    }
}
