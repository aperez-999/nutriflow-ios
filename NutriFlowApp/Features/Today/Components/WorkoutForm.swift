import SwiftUI

/// A workout being logged or edited: a lifting day as one session, cardio by machine (by speed
/// and incline where they matter), or anything else. Its calories come from `WorkoutCalories`,
/// unless the user typed their own (from a watch, say).
struct WorkoutDraft: Equatable {
    enum Mode: String, CaseIterable, Identifiable {
        case lifting = "Lifting", cardio = "Cardio", other = "Other"
        var id: String { rawValue }
    }

    var mode = Mode.lifting
    var liftingDay: LiftingDay? = .push
    var cardio = CardioActivity.treadmill
    var other = OtherActivity.yoga
    var name = LiftingDay.push.workoutName
    var minutes = 60
    var effort = Workout.Intensity.medium
    /// km/h and %, for the treadmill, runs and walks.
    var kmh = CardioActivity.treadmill.startingKmh
    var incline = 0.0
    var usingOwn = false
    var ownCalories = ""
    /// A described workout's MET, used until the activity is changed.
    var describedMET: Double?

    init() {}

    /// A logged workout, ready to change. Its calories stay as logged unless they match what
    /// the formulas give, so a watch's number isn't replaced by opening it.
    init(workout: Workout, kg: Double) {
        let title = workout.workoutName ?? ""
        switch workout.type {
        case .strength:
            mode = .lifting
            liftingDay = workout.activity.flatMap(LiftingDay.init(rawValue:)) ?? LiftingDay(workout)
        case .cardio:
            mode = .cardio
            cardio = workout.activity.flatMap(CardioActivity.init(rawValue:)) ?? CardioActivity(matching: title)
        default:
            mode = .other
            other = workout.activity.flatMap(OtherActivity.init(rawValue:)) ?? OtherActivity(matching: title, type: workout.type)
        }
        name = title
        minutes = max(Int(workout.duration.rounded()), 5)
        effort = workout.intensity ?? .medium
        kmh = workout.speedKmh ?? cardio.startingKmh
        incline = workout.inclinePercent ?? 0
        let logged = workout.caloriesBurned.rounded()
        if abs(estimatedCalories(kg: kg).rounded() - logged) > max(logged * 0.03, 2) {
            usingOwn = true
            ownCalories = String(Int(logged))
        }
    }

    var type: Workout.Kind {
        switch mode {
        case .lifting: .strength
        case .cardio: .cardio
        case .other: other.type
        }
    }

    /// Measured by speed (and incline) rather than effort.
    var bySpeed: Bool { mode == .cardio && cardio.usesSpeed && describedMET == nil }

    /// What it was, saved with it so editing finds it again.
    var activity: String? {
        guard describedMET == nil else { return nil }
        return switch mode {
        case .lifting: liftingDay?.rawValue
        case .cardio: cardio.rawValue
        case .other: other.rawValue
        }
    }

    /// How hard it was, for readiness: picked, or from speed and incline.
    var intensity: Workout.Intensity {
        guard bySpeed else { return effort }
        let grade = cardio.usesIncline ? incline : 0
        if kmh >= 9 || (kmh >= 6 && grade >= 8) { return .high }
        if kmh >= 6.5 || grade >= 5 { return .medium }
        return .low
    }

    func estimatedCalories(kg: Double) -> Double {
        let minutes = Double(minutes)
        if let describedMET { return WorkoutCalories.fromMET(describedMET, minutes: minutes, kg: kg) }
        switch mode {
        case .lifting:
            return WorkoutCalories.lifting(effort: effort, minutes: minutes, kg: kg)
        case .cardio where cardio.usesSpeed:
            return WorkoutCalories.moving(kmh: kmh, inclinePercent: cardio.usesIncline ? incline : 0, minutes: minutes, kg: kg)
        case .cardio:
            return WorkoutCalories.fromMET(cardio.met(effort), minutes: minutes, kg: kg)
        case .other:
            return WorkoutCalories.fromMET(other.met(effort), minutes: minutes, kg: kg)
        }
    }

    func calories(kg: Double) -> Double {
        usingOwn ? (ownCalories.number ?? 0) : estimatedCalories(kg: kg).rounded()
    }

    // MARK: Changes

    mutating func setMode(_ new: Mode) {
        guard new != mode else { return }
        mode = new
        describedMET = nil
        minutes = new == .lifting ? 60 : 30
        followName()
    }

    mutating func pick(_ day: LiftingDay) {
        liftingDay = liftingDay == day ? nil : day
        describedMET = nil
        followName()
    }

    mutating func pick(_ activity: CardioActivity) {
        cardio = activity
        kmh = activity.startingKmh
        incline = 0
        describedMET = nil
        followName()
    }

    mutating func pick(_ activity: OtherActivity) {
        other = activity
        describedMET = nil
        followName()
    }

    /// Minutes change; a typed number moves with them, at its own rate.
    mutating func setMinutes(_ new: Int) {
        let new = min(max(new, 5), 600)
        if usingOwn, let own = ownCalories.number, minutes > 0 {
            ownCalories = String(Int((own * Double(new) / Double(minutes)).rounded()))
        }
        minutes = new
    }

    /// The same length, effort and pace as a past session.
    mutating func repeatLast(_ workout: Workout) {
        minutes = max(Int(workout.duration.rounded()), 5)
        if let intensity = workout.intensity { effort = intensity }
        if let speed = workout.speedKmh { kmh = speed }
        if let grade = workout.inclinePercent { incline = grade }
        if let name = workout.workoutName, !name.isEmpty { self.name = name }
        usingOwn = false
    }

    /// What a described workout reads as.
    mutating func apply(_ read: WorkoutEstimate.Read) {
        mode = switch read.type {
        case .strength: .lifting
        case .cardio: .cardio
        default: .other
        }
        name = read.workoutName
        effort = read.intensity
        minutes = min(max(Int(read.duration.rounded()), 5), 600)
        describedMET = read.met
        usingOwn = false
    }

    /// The name follows the picked day or activity until the user writes their own.
    private mutating func followName() {
        let generic = Set(LiftingDay.allCases.map(\.workoutName) + CardioActivity.allCases.map(\.rawValue)
                          + OtherActivity.allCases.map(\.rawValue) + ["Lifting", ""])
        guard generic.contains(name.trimmingCharacters(in: .whitespaces)) else { return }
        name = switch mode {
        case .lifting: liftingDay?.workoutName ?? "Lifting"
        case .cardio: cardio.rawValue
        case .other: other.rawValue
        }
    }

    // MARK: Saving

    func newWorkout(on day: Date, kg: Double) -> NewWorkout {
        NewWorkout(date: DayKey(day).storedDate(), type: type, workoutName: name.trimmingCharacters(in: .whitespaces),
                   duration: Double(minutes), caloriesBurned: calories(kg: kg), intensity: intensity,
                   activity: activity, speedKmh: bySpeed ? kmh : nil,
                   inclinePercent: bySpeed && cardio.usesIncline ? incline : nil)
    }

    /// What changed against the workout as logged, and against how this form first read it
    /// (so a guessed speed isn't saved just by opening).
    func change(from workout: Workout, start: WorkoutDraft, kg: Double) -> WorkoutChange {
        var change = WorkoutChange()
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        if trimmed != (workout.workoutName ?? "") { change.workoutName = trimmed }
        if type != workout.type { change.type = type }
        if Double(minutes) != workout.duration.rounded() { change.duration = Double(minutes) }
        if intensity != (workout.intensity ?? .medium) { change.intensity = intensity }
        let kcal = calories(kg: kg)
        if abs(kcal - workout.caloriesBurned) >= 1 { change.caloriesBurned = kcal.rounded() }
        if activity != start.activity || (workout.activity == nil && self != start), let activity {
            change.activity = activity
        }
        if bySpeed {
            if kmh != start.kmh || workout.speedKmh == nil && self != start { change.speedKmh = kmh }
            if cardio.usesIncline, incline != start.incline || workout.inclinePercent == nil && self != start {
                change.inclinePercent = incline
            }
        } else if workout.speedKmh != nil {
            change.clearsSpeed = true
        }
        return change
    }
}

/// The fields of a `WorkoutDraft`, shared by logging and editing.
struct WorkoutFields: View {
    @Binding var draft: WorkoutDraft
    /// The user's latest weight; nil uses `WorkoutCalories.fallbackKg`.
    let kg: Double?
    /// Past workouts, newest first, for "Same as last time"; empty hides it.
    var history: [Workout] = []

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue

    private static let liftingMinutes = [30, 45, 60, 75, 90]
    private static let cardioMinutes = [10, 20, 30, 45, 60]

    private var weight: Double { kg ?? WorkoutCalories.fallbackKg }
    private var isUS: Bool { UnitSystem(rawValue: system) == .us }
    private var calories: Double { draft.calories(kg: weight) }

    /// The last session of what's picked: the same lifting day, machine or activity.
    private var last: Workout? {
        guard draft.describedMET == nil else { return nil }
        return history.first { workout in
            switch draft.mode {
            case .lifting:
                guard workout.type == .strength, let day = draft.liftingDay else { return false }
                return (workout.activity.flatMap(LiftingDay.init(rawValue:)) ?? LiftingDay(workout)) == day
            case .cardio:
                guard workout.type == .cardio else { return false }
                return (workout.activity.flatMap(CardioActivity.init(rawValue:)) ?? CardioActivity(matching: workout.title)) == draft.cardio
            case .other:
                guard workout.type != .strength && workout.type != .cardio else { return false }
                return (workout.activity.flatMap(OtherActivity.init(rawValue:))
                        ?? OtherActivity(matching: workout.title, type: workout.type)) == draft.other
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            ChoiceBar(label: "What was it?", options: WorkoutDraft.Mode.allCases,
                      selection: Binding(get: { draft.mode }, set: { draft.setMode($0) }), flow: .train)

            switch draft.mode {
            case .lifting: liftingFields
            case .cardio: cardioFields
            case .other: otherFields
            }

            if let last { lastTime(last) }

            FormField(label: "Name") {
                TextField("Name", text: $draft.name)
                    .textInputAutocapitalization(.sentences)
                    .accessibilityIdentifier("workoutName")
            }

            minutesField

            if !draft.bySpeed {
                ChoiceBar(label: "Effort", options: Workout.Intensity.allCases, selection: $draft.effort,
                          title: \.effort, flow: .train)
            }

            caloriesRow
        }
        .animation(.nfExpand, value: draft.mode)
        .animation(.nfExpand, value: draft.cardio)
        .animation(.nfExpand, value: draft.usingOwn)
        .animation(.nfExpand, value: last?.id)
        .haptic(.selection, trigger: draft.liftingDay)
        .haptic(.selection, trigger: draft.cardio)
        .haptic(.selection, trigger: draft.other)
    }

    // MARK: Modes

    /// The day of the split; the exercises in it don't need their own minutes.
    private var liftingFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Day")
                .nfFont(.label)
                .foregroundStyle(.ink)
            FlowLayout(spacing: 8) {
                ForEach(LiftingDay.allCases) { day in
                    chip(day.rawValue, isOn: draft.liftingDay == day) { draft.pick(day) }
                }
            }
        }
        .transition(.nfArrive)
    }

    private var cardioFields: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            FlowLayout(spacing: 8) {
                ForEach(CardioActivity.allCases) { activity in
                    chip(activity.rawValue, isOn: draft.cardio == activity) { draft.pick(activity) }
                }
            }
            if draft.bySpeed {
                VStack(spacing: 12) {
                    stepperRow("Speed", value: speedText, less: "Slower", more: "Faster",
                               canLess: draft.kmh > 2.1, canMore: draft.kmh < 24.9) { stepSpeed($0) }
                    if draft.cardio.usesIncline {
                        stepperRow("Incline", value: "\(draft.incline.fieldText)%", less: "Less incline", more: "More incline",
                                   canLess: draft.incline > 0, canMore: draft.incline < 15) {
                            draft.incline = min(max(draft.incline + $0 * 0.5, 0), 15)
                        }
                    }
                }
                .padding(Space.inset)
                .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control))
                .transition(.nfArrive)
            }
        }
        .transition(.nfArrive)
    }

    private var otherFields: some View {
        FlowLayout(spacing: 8) {
            ForEach(OtherActivity.allCases) { activity in
                chip(activity.rawValue, isOn: draft.other == activity) { draft.pick(activity) }
            }
        }
        .transition(.nfArrive)
    }

    /// "Last Push day · Mon · 60 min · Hard", and one tap to do it the same way.
    private func lastTime(_ workout: Workout) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "clock.arrow.circlepath")
                .foregroundStyle(Flow.train.text)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Last time, \(workout.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Text(workout.detail(us: isUS))
                    .nfFont(.label)
                    .foregroundStyle(.ink)
            }
            Spacer(minLength: 8)
            Button("Same again") { draft.repeatLast(workout) }
                .nfFont(.label)
                .foregroundStyle(.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .overlay(Capsule().strokeBorder(.border))
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("sameAgain")
        }
        .accessibilityElement(children: .contain)
        .transition(.nfArrive)
    }

    // MARK: Fields

    private var minutesField: some View {
        let quick = draft.mode == .lifting ? Self.liftingMinutes : Self.cardioMinutes
        return VStack(alignment: .leading, spacing: 10) {
            stepperRow(draft.mode == .lifting ? "Session length" : "Time", value: "\(draft.minutes) min",
                       less: "Five minutes less", more: "Five minutes more",
                       canLess: draft.minutes > 5, canMore: draft.minutes < 600) { draft.setMinutes(draft.minutes + Int($0) * 5) }
            HStack(spacing: 8) {
                ForEach(quick, id: \.self) { option in
                    Button("\(option)") { draft.setMinutes(option) }
                        .nfFont(.label)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .accentFill(.capsule, isOn: draft.minutes == option)
                        .overlay(Capsule().strokeBorder(.border))
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(option) minutes")
                }
            }
        }
        .haptic(.selection, trigger: draft.minutes)
    }

    /// The estimate, large, with what it's based on; or the user's own number.
    private var caloriesRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            if draft.usingOwn {
                NumberField(label: "Calories burned", unit: "kcal", text: $draft.ownCalories, allowsDecimals: false, identifier: "caloriesBurned")
                Button("Use the estimate instead") { draft.usingOwn = false }
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .frame(minHeight: 32)
                    .accessibilityIdentifier("useEstimate")
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text("Calories burned")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    Spacer()
                    Text("≈ \(Int(calories)) kcal")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(value: calories))
                        .accessibilityIdentifier("workoutCalories")
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(kg == nil ? "For \(Self.weightText(weight, us: isUS)). Add your weight for a closer number."
                                   : "Active calories, for \(Self.weightText(weight, us: isUS)).")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                    Spacer(minLength: 8)
                    Button("Use my own") {
                        draft.ownCalories = String(Int(draft.estimatedCalories(kg: weight).rounded()))
                        draft.usingOwn = true
                    }
                    .nfFont(.caption)
                    .foregroundStyle(.ink)
                    .underline()
                    .frame(minHeight: 32)
                    .accessibilityIdentifier("useOwnCalories")
                }
            }
        }
        .padding(Space.inset)
        .background(Flow.train.subtle, in: .rect(cornerRadius: Radius.control))
        .animation(.nfFast, value: calories)
    }

    // MARK: Pieces

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .nfFont(.label)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .accentFill(.capsule, isOn: isOn)
            .overlay(Capsule().strokeBorder(.border))
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func stepperRow(_ label: String, value: String, less: String, more: String,
                            canLess: Bool, canMore: Bool, step: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(label)
                .nfFont(.label)
                .foregroundStyle(.ink)
            Spacer()
            StepButton(systemImage: "minus", label: less, isEnabled: canLess) { step(-1) }
            Text(value)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 84)
                .accessibilityIdentifier("value-\(label)")
            StepButton(systemImage: "plus", label: more, isEnabled: canMore) { step(1) }
        }
    }

    /// "5.5 km/h" or "3.5 mph"; steps of half a unit in either.
    private var speedText: String {
        isUS ? "\((((draft.kmh / 1.609344) * 10).rounded() / 10).fieldText) mph" : "\(draft.kmh.fieldText) km/h"
    }

    private func stepSpeed(_ direction: Double) {
        if isUS {
            let mph = ((draft.kmh / 1.609344) * 2).rounded() / 2 + direction * 0.5
            draft.kmh = min(max(mph, 1.5), 15) * 1.609344
        } else {
            draft.kmh = min(max((draft.kmh * 2).rounded() / 2 + direction * 0.5, 2), 25)
        }
    }

    private static func weightText(_ kg: Double, us: Bool) -> String {
        us ? "\(Int((kg * 2.20462).rounded())) lb" : "\(Int(kg.rounded())) kg"
    }
}
