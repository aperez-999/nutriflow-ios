import SwiftUI

/// "After this": the day's calories and protein before and after this food, and what's left.
struct FoodFitCard: View {
    let fit: FoodFit

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("After this")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                Text(fit.headline)
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .contentTransition(.opacity)
            }

            FitMeter(
                label: "Calories",
                flow: .fuel,
                fractions: fit.calorieFractions,
                detail: "\(Int(fit.caloriesBefore.rounded()).formatted()) to \(Int(fit.caloriesAfter.rounded()).formatted()) of \(Int(fit.calorieGoal).formatted()) kcal"
            )
            FitMeter(
                label: "Protein",
                flow: .fuel,
                fractions: fit.proteinFractions,
                detail: "\(Int(fit.proteinBefore.rounded())) to \(Int(fit.proteinAfter.rounded())) of \(Int(fit.proteinGoal)) g"
            )

            VStack(alignment: .leading, spacing: 6) {
                ForEach(fit.notes, id: \.self) { note in
                    Text(note)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .panel()
        .animation(.nfBase, value: fit)
        .accessibilityElement(children: .combine)
    }
}

/// A bar toward a goal: what's already logged, then (lighter) what this food adds.
private struct FitMeter: View {
    let label: String
    let flow: Flow
    let fractions: (before: Double, after: Double)
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .nfFont(.label)
                    .foregroundStyle(flow.text)
                Spacer()
                Text(detail)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.ink.opacity(0.08))
                    Capsule()
                        .fill(flow.solid.opacity(0.4))
                        .frame(width: proxy.size.width * fractions.after)
                    Capsule()
                        .fill(flow.solid)
                        .frame(width: proxy.size.width * fractions.before)
                }
            }
            .frame(height: 10)
            .animation(.nfFill, value: fractions.after)
        }
    }
}
