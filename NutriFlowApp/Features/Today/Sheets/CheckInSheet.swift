import SwiftUI

/// The morning check-in: energy, where it's sore and the time there is, with sleep under them
/// (filled in by Apple Health when connected). The top shows today's plan the answers make,
/// live: a session that fits, and what changes on the plate. Water and weight wait under More.
struct CheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isUpdate: Bool
    let goals: User.Goals
    /// Calories eaten so far today, for the plan.
    var calories: Double = 0
    var health: HealthReading?
    /// The last workout's name, so a day with nothing sore turns to what wasn't trained.
    var lastWorkout: String?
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
         lastWorkout: String? = nil,
         preview: @escaping (CheckIn) -> Readiness, onSave: @escaping (CheckIn) async throws -> Void,
         savedWeightKg: Double? = nil, onSaveWeight: ((Double, Bool) async throws -> Void)? = nil) {
        _draft = State(initialValue: checkIn)
        self.isUpdate = isUpdate
        self.goals = goals
        self.calories = calories
        self.health = health
        self.lastWorkout = lastWorkout
        self.savedWeightKg = savedWeightKg
        self.onSaveWeight = onSaveWeight
        let units = UnitSystem.current
        _weightText = State(initialValue: savedWeightKg.map { WeightUnit.typed(fromKilograms: $0, system: units).fieldText } ?? "")
        // Open when a weight is already in it.
        _showsMore = State(initialValue: savedWeightKg != nil)
        // Older check-ins said soreness as a number; asked again, they start from nothing sore.
        if checkIn.soreAreas == nil {
            _draft = State(initialValue: { var draft = checkIn; draft.soreAreas = []; draft.soreness = CheckIn.soreness(for: []); return draft }())
        }
        self.preview = preview
        self.onSave = onSave
    }

    var body: some View {
        let readiness = preview(draft)
        SheetScaffold(title: isUpdate ? "Your check-in" : "Check in", detail: nil) {
            VStack(alignment: .leading, spacing: 28) {
                PlanPreview(readiness: readiness,
                            plan: DayPlan.make(checkIn: draft, level: readiness.level, goals: goals, lastWorkout: lastWorkout))

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                ChoiceBar(label: "Energy", options: EnergyChoice.allCases, selection: energy, flow: .recover)
                    .accessibilityIdentifier("checkInEnergy")
                soreAreas
                ChoiceBar(label: "Time to train", options: TrainingTime.allCases, selection: time, title: \.title, flow: .recover)
                    .accessibilityIdentifier("checkInTime")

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
            Text("Sore")
                .nfFont(.label)
                .foregroundStyle(.ink)
            FlowLayout(spacing: 8) {
                ForEach(BodyArea.allCases) { area in
                    AreaChip(title: area.title, isOn: sore.contains(area)) {
                        var next = sore
                        if next.contains(area) { next.remove(area) } else { next.insert(area) }
                        setSore(next)
                    }
                    .accessibilityIdentifier("sore-\(area.rawValue)")
                }
                AreaChip(title: "None", isOn: sore.isEmpty) { setSore([]) }
                    .accessibilityIdentifier("sore-none")
            }
        }
        .haptic(.selection, trigger: draft.soreAreas)
    }

    private func setSore(_ areas: Set<BodyArea>) {
        let ordered = BodyArea.allCases.filter(areas.contains)
        draft.soreAreas = ordered
        draft.soreness = CheckIn.soreness(for: ordered)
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
private struct PlanPreview: View {
    let readiness: Readiness
    let plan: DayPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ScoreRing(score: readiness.score, size: 28)
                Text("Readiness \(readiness.score) · \(readiness.level.verdict)")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .contentTransition(.numericText(value: Double(readiness.score)))
            }
            Text(plan.session)
                .nfFont(.title)
                .foregroundStyle(readiness.level.flow.text)
                .contentTransition(.opacity)
                .accessibilityIdentifier("planSession")
            Text(plan.detail)
                .nfFont(.label)
                .foregroundStyle(.ink)
                .contentTransition(.opacity)
            if let fuel = plan.fuel {
                Text(fuel)
                    .nfFont(.caption)
                    .foregroundStyle(Flow.fuel.text)
                    .transition(.opacity)
            }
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
                .background(isOn ? Flow.recover.subtle : Color.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(isOn ? Flow.recover.solid.opacity(0.4) : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
    }
}
