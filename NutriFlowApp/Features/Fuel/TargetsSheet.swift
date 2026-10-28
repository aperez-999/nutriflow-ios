import SwiftUI

/// Calorie and macro targets: a preset split of a calorie number, or grams of each macro.
/// And whether the day's verdict moves the carbs.
struct TargetsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (User.Goals) async throws -> Void

    private enum Choice: Hashable {
        case preset(MacroSplit)
        case custom
    }

    private let goals: User.Goals
    @State private var choice: Choice
    @State private var calories: Int
    @State private var custom: FuelTargets
    @State private var followsVerdict: Bool
    @State private var pushBoost: Int
    @State private var recoveryCut: Int
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(goals: User.Goals, onSave: @escaping (User.Goals) async throws -> Void) {
        self.goals = goals
        self.onSave = onSave
        let current = FuelTargets(goals: goals)
        // Open on the preset the targets match, if any.
        let preset = MacroSplit.allCases.first { split in
            let targets = split.targets(calories: goals.dailyCalories)
            return abs(targets.protein - current.protein) <= 1 && abs(targets.carbs - current.carbs) <= 1
                && abs(targets.fats - current.fats) <= 1
        }
        _choice = State(initialValue: preset.map(Choice.preset) ?? .custom)
        _calories = State(initialValue: goals.dailyCalories)
        _custom = State(initialValue: current)
        _followsVerdict = State(initialValue: goals.fuelFollowsVerdict)
        _pushBoost = State(initialValue: goals.pushCarbBoost)
        _recoveryCut = State(initialValue: goals.recoveryCarbCut)
    }

    private var targets: FuelTargets {
        switch choice {
        case .preset(let split): split.targets(calories: calories)
        case .custom: FuelTargets(calories: custom.macroCalories, protein: custom.protein, carbs: custom.carbs, fats: custom.fats)
        }
    }

    private var isValid: Bool {
        (800...6000).contains(targets.calories) && (20...400).contains(targets.protein)
            && (0...1000).contains(targets.carbs) && (0...400).contains(targets.fats)
    }

    var body: some View {
        SheetScaffold(title: "Fuel targets", detail: "What Fuel and Today measure your eating against.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Split")
                        .font(.nfLabel)
                        .foregroundStyle(.ink)
                    VStack(spacing: 0) {
                        ForEach(MacroSplit.allCases) { split in
                            ChoiceRow(title: split.rawValue, detail: split.detail, isSelected: choice == .preset(split)) {
                                choice = .preset(split)
                            }
                            Divider().overlay(Color.border)
                        }
                        ChoiceRow(title: "Custom", detail: "Set the grams of each yourself", isSelected: choice == .custom) {
                            if case .preset = choice { custom = targets }
                            choice = .custom
                        }
                    }
                    .background(.surface, in: .rect(cornerRadius: Radius.control))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
                }

                VStack(spacing: 0) {
                    switch choice {
                    case .preset:
                        GoalStepper(flow: .fuel, label: "Calories", unit: "a day", value: $calories, range: 800...6000, step: 50)
                        Divider().overlay(Color.border)
                        MacroSummary(targets: targets)
                    case .custom:
                        GoalStepper(flow: .fuel, label: "Protein", unit: "g a day", value: $custom.protein, range: 20...400, step: 5)
                        Divider().overlay(Color.border)
                        GoalStepper(flow: .fuel, label: "Carbs", unit: "g a day", value: $custom.carbs, range: 0...1000, step: 5)
                        Divider().overlay(Color.border)
                        GoalStepper(flow: .fuel, label: "Fat", unit: "g a day", value: $custom.fats, range: 0...400, step: 5)
                        Divider().overlay(Color.border)
                        Text("Adds up to \(targets.calories.formatted()) kcal a day.")
                            .font(.nfLabel)
                            .foregroundStyle(isValid ? Color.ink : Color.danger)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 12)
                    }
                }
                .panel(padding: 16)
                .animation(.nfBase, value: choice)

                VStack(alignment: .leading, spacing: 0) {
                    Toggle(isOn: $followsVerdict) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Follow my verdict")
                                .font(.nfHeadline)
                                .foregroundStyle(.ink)
                            Text("Carbs move with the day: more to train on when you're ready to push, fewer when the day is for recovery. Protein and fat stay the same.")
                                .font(.nfCaption)
                                .foregroundStyle(.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .tint(Flow.fuel.solid)
                    .padding(.bottom, 8)
                    if followsVerdict {
                        Divider().overlay(Color.border)
                        GoalStepper(flow: .train, label: "Push days", unit: "% more carbs", value: $pushBoost, range: 0...50, step: 5)
                        Divider().overlay(Color.border)
                        GoalStepper(flow: .recover, label: "Recovery days", unit: "% fewer carbs", value: $recoveryCut, range: 0...40, step: 5)
                    }
                }
                .panel(padding: 16)
                .animation(.nfBase, value: followsVerdict)
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save targets") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving || !isValid)
            .accessibilityIdentifier("saveTargets")
        }
    }

    private func save() {
        let targets = targets
        var updated = goals
        updated.dailyCalories = targets.calories
        updated.dailyProtein = targets.protein
        updated.dailyCarbs = targets.carbs
        updated.dailyFats = targets.fats
        updated.fuelFollowsVerdict = followsVerdict
        updated.pushCarbBoost = pushBoost
        updated.recoveryCarbCut = recoveryCut
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(updated)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// One choice in a list, with a check when it's the one picked.
private struct ChoiceRow: View {
    let title: String
    let detail: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Text(detail)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(isSelected ? Color.ink : Color.border)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .sensoryFeedback(.selection, trigger: isSelected) { _, new in new }
    }
}

/// The grams a preset gives, in a row.
private struct MacroSummary: View {
    let targets: FuelTargets

    var body: some View {
        HStack(spacing: 0) {
            figure(targets.protein, "g protein")
            figure(targets.carbs, "g carbs")
            figure(targets.fats, "g fat")
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ value: Int, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value, format: .number)
                .font(.custom("BigShoulders-ExtraBold", size: 28, relativeTo: .title2))
                .foregroundStyle(.ink)
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(value)))
            Text(unit)
                .font(.nfCaption)
                .foregroundStyle(Flow.fuel.text)
        }
        .frame(maxWidth: .infinity)
        .animation(.nfFast, value: value)
    }
}
