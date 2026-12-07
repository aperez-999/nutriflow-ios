import SwiftUI

/// The morning check-in: two questions, energy and soreness, with sleep under them. With Apple
/// Health, sleep and the heart numbers are already filled in, so checking in is two taps.
/// Water and weight wait under More. The top shows the verdict the answers make, live.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isUpdate: Bool
    let goals: User.Goals
    /// Calories eaten so far today, for the plan.
    var calories: Double = 0
    var health: HealthReading?
    /// The readiness today would have with this check-in.
    let preview: (CheckIn) -> Readiness
    let onSave: (CheckIn) async throws -> Void
    /// Today's weight, if already logged.
    var savedWeightKg: Double?
    /// Saves a weight in kilograms; true when it came from Apple Health unchanged.
    var onSaveWeight: ((Double, Bool) async throws -> Void)?

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var draft: CheckIn
    @State private var weightText = ""
    @State private var healthWeightText: String?
    @State private var measured: HealthSignals?
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// Sleep from Health shows as a line; Change brings back the slider.
    @State private var editsSleep = false
    @State private var showsMore: Bool

    init(checkIn: CheckIn, isUpdate: Bool, goals: User.Goals, calories: Double = 0, health: HealthReading? = nil,
         preview: @escaping (CheckIn) -> Readiness, onSave: @escaping (CheckIn) async throws -> Void,
         savedWeightKg: Double? = nil, onSaveWeight: ((Double, Bool) async throws -> Void)? = nil) {
        _draft = State(initialValue: checkIn)
        self.isUpdate = isUpdate
        self.goals = goals
        self.calories = calories
        self.health = health
        self.savedWeightKg = savedWeightKg
        self.onSaveWeight = onSaveWeight
        let units = UnitSystem.current
        _weightText = State(initialValue: savedWeightKg.map { WeightUnit.typed(fromKilograms: $0, system: units).fieldText } ?? "")
        // Open when a weight is already in it.
        _showsMore = State(initialValue: savedWeightKg != nil)
        self.preview = preview
        self.onSave = onSave
    }

    var body: some View {
        let readiness = preview(draft)
        SheetScaffold(title: isUpdate ? "Your check-in" : "Check in", detail: "Two quick questions. Your day adjusts to them.") {
            VStack(alignment: .leading, spacing: 28) {
                VerdictPreview(readiness: readiness,
                               plan: DaySummary.plan(readiness: readiness, calories: calories, calorieGoal: Double(goals.dailyCalories)),
                               carbs: FuelTargets.today(goals: goals, level: readiness.level).carbs,
                               usualCarbs: FuelTargets(goals: goals).carbs)

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                ChoiceBar(rating: "Energy", selection: $draft.energy, flow: .recover, low: "drained", high: "charged")
                ChoiceBar(rating: "Soreness", selection: $draft.soreness, flow: .recover, low: "none", high: "very sore")

                sleep

                more
            }
            .animation(.nfBase, value: draft)
            .animation(.nfBase, value: measured)
            .animation(.nfBase, value: showsMore)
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

    /// Last night's sleep: Health's reading as a line, or a slider.
    @ViewBuilder
    private var sleep: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Sleep last night")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                Spacer()
                Text("\(draft.sleepHours.fieldText) h")
                    .nfFont(.headline)
                    .foregroundStyle(Flow.recover.text)
                    .contentTransition(.numericText(value: draft.sleepHours))
            }
            if let summary = measured?.summary, !editsSleep {
                HStack(alignment: .firstTextBaseline) {
                    MeasuredNote(summary: summary)
                    Spacer(minLength: 8)
                    Button("Change") { withAnimation(.nfExpand) { editsSleep = true } }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                }
                .transition(.nfArrive)
            } else {
                Slider(value: $draft.sleepHours, in: CheckIn.sleepRange, step: 0.5)
                    .tint(.recover)
                    .accessibilityLabel("Sleep last night")
                    .accessibilityValue("\(draft.sleepHours.fieldText) hours")
                    .haptic(.selection, trigger: draft.sleepHours)
            }
        }
    }

    /// Water and weight: optional, closed until wanted.
    private var more: some View {
        VStack(alignment: .leading, spacing: 20) {
            Button { withAnimation(.nfExpand) { showsMore.toggle() } } label: {
                HStack {
                    Text("Water and weight")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    Text("Optional")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                        .rotationEffect(.degrees(showsMore ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("checkInMore")

            if showsMore {
                HStack {
                    Text("Water so far")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    Spacer()
                    StepButton(systemImage: "minus", label: "One less cup of water", isEnabled: draft.waterCups > 0) {
                        draft.waterCups -= 1
                    }
                    Text("\(draft.waterCups) cups")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText(value: Double(draft.waterCups)))
                        .frame(minWidth: 76)
                    StepButton(systemImage: "plus", label: "One more cup of water", isEnabled: draft.waterCups < 20) {
                        draft.waterCups += 1
                    }
                }
                .haptic(.selection, trigger: draft.waterCups)
                .transition(.nfArrive)

                if onSaveWeight != nil {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weight")
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                            Text(healthWeightText != nil && weightText == healthWeightText ? "From Apple Health" : "For your weekly check-in")
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                        }
                        Spacer()
                        TextField("Weight", text: $weightText, prompt: .placeholder("0"))
                            .nfFont(.headline)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.decimalPad)
                            .frame(width: 72)
                            .accessibilityIdentifier("checkInWeight")
                        Text(UnitSystem(rawValue: system) == .us ? "lb" : "kg")
                            .nfFont(.label)
                            .foregroundStyle(.inkMuted)
                    }
                    .transition(.nfArrive)
                }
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
        if weightText.isEmpty, let kg = signals.weightKg {
            let text = WeightUnit.typed(fromKilograms: kg, system: UnitSystem(rawValue: system) ?? .metric).fieldText
            weightText = text
            healthWeightText = text
            showsMore = true
        }
    }

    /// A weight that was typed (or came from Health) and isn't already the saved one.
    private func saveWeight() async throws {
        guard let onSaveWeight, let typed = weightText.number, typed > 0 else { return }
        let units = UnitSystem(rawValue: system) ?? .metric
        let kg = WeightUnit.kilograms(from: typed, system: units)
        if let savedWeightKg, abs(savedWeightKg - kg) < 0.05 { return }
        try await onSaveWeight((kg * 10).rounded() / 10, weightText == healthWeightText)
    }

    /// A typed weight the server would refuse (25 to 350 kg), caught before anything is saved.
    private var weightProblem: String? {
        guard let typed = weightText.number else { return nil }
        let kg = WeightUnit.kilograms(from: typed, system: UnitSystem(rawValue: system) ?? .metric)
        return (25...350).contains(kg) ? nil : "That weight doesn’t look right. Check it, or leave it empty."
    }

    private func save() {
        if let weightProblem {
            errorMessage = weightProblem
            return
        }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(draft)
                try await saveWeight()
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

/// What this check-in does to today, live: the verdict and score, and in one line what it means
/// for training and carbs.
private struct VerdictPreview: View {
    let readiness: Readiness
    let plan: DaySummary.Plan
    let carbs: Int
    let usualCarbs: Int

    private var carbsLine: String {
        let change = carbs - usualCarbs
        if change > 0 { return "\(carbs) g carbs (+\(change))" }
        if change < 0 { return "\(carbs) g carbs (−\(-change))" }
        return "\(carbs) g carbs"
    }

    var body: some View {
        HStack(spacing: 16) {
            ScoreRing(score: readiness.score, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text("With this check-in")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Text("\(readiness.level.verdict).")
                    .nfFont(.title)
                    .foregroundStyle(readiness.level.flow.text)
                    .contentTransition(.opacity)
                    .id(readiness.level)
                    .transition(.nfArrive)
                Text("\(plan.workoutIntensity) training · \(carbsLine)")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("checkInEffects")
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .animation(.nfBase, value: readiness.level)
    }
}
