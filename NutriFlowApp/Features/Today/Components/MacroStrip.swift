import SwiftUI

/// Calories and macros for the chosen amount, in one row.
struct MacroStrip: View {
    let nutrition: Nutrition

    var body: some View {
        HStack(spacing: 0) {
            figure("\(Int(nutrition.calories.rounded()))", "kcal")
            divider
            figure(nutrition.protein.fieldText, "g protein")
            divider
            figure(nutrition.carbs.fieldText, "g carbs")
            divider
            figure(nutrition.fats.fieldText, "g fat")
        }
        .padding(.vertical, 12)
        .background(Flow.fuel.subtle, in: .rect(cornerRadius: Radius.panel))
        .accessibilityElement(children: .combine)
    }

    private var divider: some View {
        Rectangle().fill(Flow.fuel.solid.opacity(0.25)).frame(width: 1, height: 32)
    }

    private func figure(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.custom("BigShoulders-ExtraBold", size: 26, relativeTo: .title2))
                .foregroundStyle(.ink)
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(unit)
                .font(.nfCaption)
                .foregroundStyle(Flow.fuel.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }
}
