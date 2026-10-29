import SwiftUI

/// "Describe it": type what you ate, get an estimate per item, make any item smaller or
/// bigger (or remove it), and the totals fill the meal form to check and log. Always called an
/// estimate; nothing is logged from here.
struct DescribeMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let estimate: (String) async throws -> MealEstimate
    /// The meal's name and its totals.
    let onUse: (String, Nutrition) -> Void

    private struct Line: Identifiable, Equatable {
        let id = UUID()
        let item: MealEstimate.Item
        /// 1 is the amount described.
        var scale = 1.0

        var grams: Double { item.grams * scale }
        var nutrition: Nutrition { item.nutrition.scaled(by: scale) }
    }

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var text = ""
    @State private var title = ""
    @State private var lines: [Line] = []
    @State private var isEstimating = false
    @State private var allowance: Allowance?
    @State private var errorMessage: String?
    @FocusState private var isWriting: Bool

    private var total: Nutrition {
        lines.reduce(.zero) {
            Nutrition(calories: $0.calories + $1.nutrition.calories, protein: $0.protein + $1.nutrition.protein,
                      carbs: $0.carbs + $1.nutrition.carbs, fats: $0.fats + $1.nutrition.fats)
        }
    }

    private var canEstimate: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 && !isEstimating }

    var body: some View {
        SheetScaffold(title: "Describe it", detail: "Say what you ate in your own words. You get an estimate to check.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                FormField(label: "What you ate") {
                    TextField("What you ate", text: $text, prompt: .placeholder("Chipotle bowl: chicken, white rice, black beans, guac"), axis: .vertical)
                        .lineLimit(2...4)
                        .padding(.vertical, 12)
                        .focused($isWriting)
                        .submitLabel(.go)
                        .onSubmit(run)
                        .accessibilityIdentifier("describeText")
                }
                .onChange(of: text) { _, new in text = String(new.prefix(300)) }

                Button(action: run) {
                    if isEstimating {
                        ProgressView()
                    } else {
                        Label(lines.isEmpty ? "Estimate" : "Estimate again", systemImage: "sparkle")
                    }
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(!canEstimate)
                .accessibilityIdentifier("estimateMeal")

                if let allowance, allowance.isLow {
                    Text("\(allowance.left) \(allowance.left == 1 ? "estimate" : "estimates") left today")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }

                if !lines.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(title)
                                .font(.nfHeadline)
                                .foregroundStyle(.ink)
                            Spacer()
                            Text("Estimate")
                                .font(.nfCaption)
                                .foregroundStyle(Flow.fuel.text)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Flow.fuel.subtle, in: .capsule)
                        }
                        .padding(.bottom, 6)
                        ForEach($lines) { $line in
                            LineRow(line: line.item.name, amount: amount(line.grams),
                                    calories: line.nutrition.calories, scale: $line.scale) {
                                lines.removeAll { $0.id == line.id }
                            }
                            if line != lines.last { RowDivider() }
                        }
                        RowDivider()
                        HStack {
                            Text("Total")
                                .font(.nfHeadline)
                            Spacer()
                            Text("\(Int(total.calories.rounded())) kcal, \(total.protein.fieldText) g protein")
                                .font(.nfLabel)
                                .monospacedDigit()
                        }
                        .foregroundStyle(.ink)
                        .padding(.top, 12)
                    }
                    .panel()
                    .transition(.nfArrive)
                }
            }
            .animation(.nfBase, value: lines)
            .errorFeedback(errorMessage)
        } action: {
            Button("Use these numbers") {
                onUse(title, total)
                dismiss()
            }
            .buttonStyle(InkButtonStyle())
            .disabled(lines.isEmpty)
            .accessibilityIdentifier("useEstimate")
        }
        .onAppear { isWriting = true }
    }

    /// "113 g" or "4 oz", in the units the person uses.
    private func amount(_ grams: Double) -> String {
        guard UnitSystem(rawValue: system) == .us, let ounce = PortionUnit.ounce.size else { return "\(Int(grams.rounded())) g" }
        let ounces = ((grams / ounce) * 2).rounded() / 2
        return "\(ounces.fieldText) oz"
    }

    private func run() {
        guard canEstimate else { return }
        isWriting = false
        isEstimating = true
        errorMessage = nil
        Task {
            do {
                let result = try await estimate(text.trimmingCharacters(in: .whitespacesAndNewlines))
                title = result.title
                lines = result.items.map { Line(item: $0) }
                allowance = result.allowance
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isEstimating = false
        }
    }
}

/// One estimated food: its amount, made smaller or bigger a quarter at a time, or removed.
private struct LineRow: View {
    let line: String
    let amount: String
    let calories: Double
    @Binding var scale: Double
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text("\(amount), \(Int(calories.rounded())) kcal")
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: calories))
            }
            Spacer(minLength: 6)
            StepButton(systemImage: "minus", label: "Less \(line)", isEnabled: scale > 0.25) { scale -= 0.25 }
            StepButton(systemImage: "plus", label: "More \(line)", isEnabled: scale < 3) { scale += 0.25 }
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .frame(width: 32, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(line)")
        }
        .padding(.vertical, 8)
        .sensoryFeedback(.selection, trigger: scale)
    }
}
