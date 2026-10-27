import SwiftUI

/// How much was eaten: servings in halves, or grams in steps of 10, whichever the food allows.
struct PortionPicker: View {
    let portions: FoodPortions
    @Binding var portion: Portion

    private var canChooseMode: Bool { portions.serving != nil && portions.allowsAmount }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if canChooseMode {
                ChoiceBar(
                    label: "Amount",
                    options: [Portion.Mode.servings, .amount],
                    selection: $portion.mode,
                    title: { $0 == .servings ? "Servings" : portions.unit == "ml" ? "Millilitres" : "Grams" }
                )
            } else {
                Text("Amount")
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(portions.describe(portion))
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText(value: portion.mode == .servings ? portion.servings : portion.amount))
                    if portion.mode == .servings, let serving = portions.serving {
                        Text(portion.servings == 1 ? serving.label : "of \(serving.label)")
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                StepButton(systemImage: "minus", label: "Less", isEnabled: canDecrease) { step(-1) }
                StepButton(systemImage: "plus", label: "More", isEnabled: canIncrease) { step(1) }
            }
            .animation(.nfFast, value: portion)
            .sensoryFeedback(.selection, trigger: portion)
        }
    }

    private var canDecrease: Bool {
        portion.mode == .servings ? portion.servings > 0.5 : portion.amount > 10
    }

    private var canIncrease: Bool {
        portion.mode == .servings ? portion.servings < 20 : portion.amount < 2000
    }

    private func step(_ direction: Double) {
        if portion.mode == .servings {
            portion.servings = min(max(portion.servings + direction * 0.5, 0.5), 20)
        } else {
            portion.amount = min(max(portion.amount + direction * 10, 10), 2000)
        }
    }
}
