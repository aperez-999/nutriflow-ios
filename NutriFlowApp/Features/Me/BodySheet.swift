import SwiftUI

/// Height, weight, birth year and sex, all optional, and the daily targets they suggest.
struct BodySheet: View {
    @Environment(\.dismiss) private var dismiss
    let user: User
    let onSave: (User.Body) async throws -> Void
    /// Saves the body and takes the suggested calories and protein as the new targets.
    let onUseTargets: (User.Body, TargetSuggestion) async throws -> Void

    @State private var heightCm: Int
    /// To a tenth, so a pound up or down isn't lost to rounding.
    @State private var weightKg: Double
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
        _weightKg = State(initialValue: user.body.weightKg ?? 70)
        _birthYear = State(initialValue: user.body.birthYear ?? 1995)
        _sex = State(initialValue: user.body.sex)
    }

    private var draft: User.Body {
        User.Body(heightCm: Double(heightCm), weightKg: (weightKg * 10).rounded() / 10, birthYear: birthYear, sex: sex, goalKg: user.body.goalKg)
    }

    private var suggestion: TargetSuggestion? {
        TargetSuggestion(body: draft, goals: user.goals, about: user.about)
    }

    var body: some View {
        SheetScaffold(title: "Your body", detail: "All optional.") {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                // First, so the result is in view and updates as the numbers below change.
                if let suggestion {
                    SuggestedTargets(suggestion: suggestion, current: user.goals) { use(suggestion) }
                }

                BodyFields(heightCm: $heightCm, weightKg: $weightKg, birthYear: $birthYear, sex: $sex)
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

/// Height, weight and birth year as − and + rows (feet, inches and pounds in US units), and sex
/// for the formula. Kept as centimetres and kilograms underneath.
struct BodyFields: View {
    @Binding var heightCm: Int
    @Binding var weightKg: Double
    @Binding var birthYear: Int
    @Binding var sex: User.Body.Sex?

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue

    private var isUS: Bool { UnitSystem(rawValue: system) == .us }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 0) {
                if isUS {
                    GoalStepper(flow: .fuel, label: "Height, feet", unit: "ft", value: feet, range: 3...7, step: 1)
                    GoalStepper(flow: .fuel, label: "Height, inches", unit: "in", value: inches, range: 0...11, step: 1)
                    RowDivider()
                    GoalStepper(flow: .fuel, label: "Weight", unit: "lb", value: pounds, range: 66...660, step: 1)
                } else {
                    GoalStepper(flow: .fuel, label: "Height", unit: "cm", value: $heightCm, range: 100...250, step: 1)
                    RowDivider()
                    GoalStepper(flow: .fuel, label: "Weight", unit: "kg", value: kilograms, range: 30...300, step: 1)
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
    }

    private var feet: Binding<Int> {
        Binding { Int(Double(heightCm) / 2.54) / 12 } set: { heightCm = Int((Double($0 * 12 + inchesValue) * 2.54).rounded()) }
    }

    private var inchesValue: Int { Int((Double(heightCm) / 2.54).rounded()) % 12 }

    private var inches: Binding<Int> {
        Binding { inchesValue } set: { heightCm = Int((Double(feet.wrappedValue * 12 + $0) * 2.54).rounded()) }
    }

    private var kilograms: Binding<Int> {
        Binding { Int(weightKg.rounded()) } set: { weightKg = Double($0) }
    }

    private var pounds: Binding<Int> {
        Binding { Int((weightKg * 2.20462).rounded()) } set: { weightKg = Double($0) / 2.20462 }
    }
}
