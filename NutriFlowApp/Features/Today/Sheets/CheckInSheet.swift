import SwiftUI

/// The morning check-in. How you feel sets today's verdict, and the verdict sets how hard to
/// train, how many carbs to eat and how to recover: the top of the sheet shows all three,
/// live, as the answers change. With Apple Health, sleep is already filled in and the heart
/// numbers count too, so checking in is two taps.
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
        self.preview = preview
        self.onSave = onSave
    }

    var body: some View {
        let readiness = preview(draft)
        SheetScaffold(title: "Morning check-in", detail: "How you feel sets today’s training, carbs and recovery.") {
            VStack(alignment: .leading, spacing: 24) {
                VerdictPreview(readiness: readiness,
                               plan: DaySummary.plan(readiness: readiness, calories: calories, calorieGoal: Double(goals.dailyCalories)),
                               carbs: FuelTargets.today(goals: goals, level: readiness.level).carbs,
                               usualCarbs: FuelTargets(goals: goals).carbs)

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

                if onSaveWeight != nil {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Weight")
                                .font(.nfLabel)
                                .foregroundStyle(.ink)
                            Text(healthWeightText != nil && weightText == healthWeightText ? "From Apple Health" : "Optional, for your weekly check-in")
                                .font(.nfCaption)
                                .foregroundStyle(.inkMuted)
                        }
                        Spacer()
                        TextField("Weight", text: $weightText, prompt: .placeholder("0"))
                            .font(.nfHeadline)
                            .multilineTextAlignment(.trailing)
                            .keyboardType(.decimalPad)
                            .frame(width: 72)
                            .accessibilityIdentifier("checkInWeight")
                        Text(UnitSystem(rawValue: system) == .us ? "lb" : "kg")
                            .font(.nfLabel)
                            .foregroundStyle(.inkMuted)
                    }
                }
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
        if weightText.isEmpty, let kg = signals.weightKg {
            let text = WeightUnit.typed(fromKilograms: kg, system: UnitSystem(rawValue: system) ?? .metric).fieldText
            weightText = text
            healthWeightText = text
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

/// What this check-in does to today: the verdict and score, then what it means for training,
/// carbs and recovery, updating as the answers change.
private struct VerdictPreview: View {
    let readiness: Readiness
    let plan: DaySummary.Plan
    let carbs: Int
    let usualCarbs: Int

    private var carbsLine: String {
        let change = carbs - usualCarbs
        if change > 0 { return "\(carbs) g carbs, \(change) more than usual" }
        if change < 0 { return "\(carbs) g carbs, \(-change) fewer than usual" }
        return "\(carbs) g carbs, as usual"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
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
            .accessibilityElement(children: .combine)

            VStack(alignment: .leading, spacing: 10) {
                effect(.train, "\(plan.workoutIntensity) intensity: \(plan.train.headline.lowercased())")
                effect(.fuel, carbsLine)
                effect(.recover, plan.recover.headline)
            }
            .accessibilityIdentifier("checkInEffects")
        }
        .padding(14)
        .background(readiness.level.flow.subtle, in: .rect(cornerRadius: Radius.panel))
        .animation(.nfBase, value: readiness.level)
    }

    private func effect(_ flow: Flow, _ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: flow.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(flow.text)
                .frame(width: 20)
            Text(text)
                .font(.nfLabel)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(flow.name): \(text)")
    }
}
