import SwiftUI

/// Height, weight, birth year and sex, all optional, and the daily targets they suggest.
struct BodySheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: User
    let onSave: (User.Body) async throws -> Void
    /// Saves the body and takes the suggested calories and protein as the new targets.
    let onUseTargets: (User.Body, TargetSuggestion) async throws -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var heightCm: Int
    @State private var weightKg: Int
    @State private var birthYear: Int
    @State private var sex: User.Body.Sex?
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(user: User, onSave: @escaping (User.Body) async throws -> Void,
         onUseTargets: @escaping (User.Body, TargetSuggestion) async throws -> Void) {
        self.user = user
        self.onSave = onSave
        self.onUseTargets = onUseTargets
        _heightCm = State(initialValue: Int((user.body.heightCm ?? 170).rounded()))
        _weightKg = State(initialValue: Int((user.body.weightKg ?? 70).rounded()))
        _birthYear = State(initialValue: user.body.birthYear ?? 1995)
        _sex = State(initialValue: user.body.sex)
    }

    private var isUS: Bool { UnitSystem(rawValue: system) == .us }

    private var draft: User.Body {
        User.Body(heightCm: Double(heightCm), weightKg: Double(weightKg), birthYear: birthYear, sex: sex, goalKg: user.body.goalKg)
    }

    private var suggestion: TargetSuggestion? {
        TargetSuggestion(body: draft, goals: user.goals, about: user.about)
    }

    var body: some View {
        SheetScaffold(title: "Your body", detail: "Optional. Only used to suggest your targets.") {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                // First, so the result is in view and updates as the numbers below change.
                if let suggestion {
                    SuggestedTargets(suggestion: suggestion, current: user.goals) { use(suggestion) }
                }

                VStack(spacing: 0) {
                    if isUS {
                        GoalStepper(flow: .fuel, label: "Height, feet", unit: "ft", value: feet, range: 3...7, step: 1)
                        GoalStepper(flow: .fuel, label: "Height, inches", unit: "in", value: inches, range: 0...11, step: 1)
                        RowDivider()
                        GoalStepper(flow: .fuel, label: "Weight", unit: "lb", value: pounds, range: 66...660, step: 1)
                    } else {
                        GoalStepper(flow: .fuel, label: "Height", unit: "cm", value: $heightCm, range: 100...250, step: 1)
                        RowDivider()
                        GoalStepper(flow: .fuel, label: "Weight", unit: "kg", value: $weightKg, range: 30...300, step: 1)
                    }
                    RowDivider()
                    GoalStepper(flow: .fuel, label: "Birth year", unit: "", value: $birthYear, range: 1920...2015, step: 1)
                }
                .panel()

                ChoiceBar(label: "Sex, for the formula", options: [User.Body.Sex?.none, .female, .male], selection: $sex) {
                    switch $0 {
                    case .female?: "Female"
                    case .male?: "Male"
                    case nil: "Rather not say"
                    }
                }
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving)
            .accessibilityIdentifier("saveBody")
        }
    }

    // US units, kept as centimetres and kilograms underneath.
    private var feet: Binding<Int> {
        Binding { Int(Double(heightCm) / 2.54) / 12 } set: { heightCm = Int((Double($0 * 12 + inchesValue) * 2.54).rounded()) }
    }

    private var inchesValue: Int { Int((Double(heightCm) / 2.54).rounded()) % 12 }

    private var inches: Binding<Int> {
        Binding { inchesValue } set: { heightCm = Int((Double(feet.wrappedValue * 12 + $0) * 2.54).rounded()) }
    }

    private var pounds: Binding<Int> {
        Binding { Int((Double(weightKg) * 2.20462).rounded()) } set: { weightKg = Int((Double($0) / 2.20462).rounded()) }
    }

    private func save() {
        run { try await onSave(draft) }
    }

    private func use(_ suggestion: TargetSuggestion) {
        run { try await onUseTargets(draft, suggestion) }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await work()
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// "Suggested: 2,650 kcal and 140 g protein", why, and a button to use them.
private struct SuggestedTargets: View {
    let suggestion: TargetSuggestion
    let current: User.Goals
    let onUse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Suggested targets")
                .nfFont(.label)
                .foregroundStyle(Flow.fuel.text)
            Text("\(suggestion.calories.formatted()) kcal and \(suggestion.protein) g protein")
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .contentTransition(.numericText(value: Double(suggestion.calories)))
            Text(suggestion.explanation)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Text("Now: \(current.dailyCalories.formatted()) kcal, \(current.dailyProtein) g")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Spacer()
                Button("Use these", action: onUse)
                    .nfFont(.label)
                    .foregroundStyle(Flow.fuel.text)
                    .disabled(suggestion.calories == current.dailyCalories && suggestion.protein == current.dailyProtein)
                    .accessibilityIdentifier("useSuggestedTargets")
            }
        }
        .padding(Space.inset)
        .background(Flow.fuel.subtle, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .animation(.nfBase, value: suggestion)
    }
}
