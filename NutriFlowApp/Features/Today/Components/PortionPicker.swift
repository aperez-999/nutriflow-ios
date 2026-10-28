import SwiftUI

/// How much was eaten: a number (typed, or stepped with − and +) of a unit picked from the
/// food's own: its serving, household measures like "cup, cooked", or grams and ounces.
/// With what's left of today, it also suggests an amount that fits.
struct PortionPicker: View {
    let portions: FoodPortions
    @Binding var portion: Portion
    /// What is left of today's calories and protein; nil when not logging for today.
    var left: Nutrition?

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var text = ""
    @FocusState private var isTyping: Bool

    private var units: [PortionUnit] { portions.units(for: UnitSystem(rawValue: system) ?? .metric) }

    private var suggestion: Portion? {
        guard let left else { return nil }
        return PortionSuggestion.suggest(portions, in: portion.unit, left: left,
                                         hour: Calendar.current.component(.hour, from: .now))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Amount")
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                Spacer()
                unitMenu
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        quantityField
                        Text(unitWords)
                            .font(.nfBody)
                            .foregroundStyle(.ink)
                            .lineLimit(2)
                    }
                    if let equivalent = portions.equivalent(of: portion) {
                        Text(equivalent)
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                    }
                }
                Spacer(minLength: 8)
                StepButton(systemImage: "minus", label: "Less", isEnabled: portion.quantity > portion.unit.range.lowerBound) { step(-1) }
                StepButton(systemImage: "plus", label: "More", isEnabled: portion.quantity < portion.unit.range.upperBound) { step(1) }
            }

            if let suggestion, suggestion != portion {
                SuggestionRow(text: suggestionText(suggestion)) { portion = suggestion }
                    .transition(.nfArrive)
            }
        }
        .animation(.nfFast, value: portion)
        .sensoryFeedback(.selection, trigger: portion) { _, _ in !isTyping }
        .onAppear { text = portion.quantity.fieldText }
        .onChange(of: portion) { if !isTyping { text = portion.quantity.fieldText } }
        .onChange(of: text) {
            // Typing is taken as it goes, kept within the unit's range.
            if let typed = Double(text.replacingOccurrences(of: ",", with: ".")), typed > 0 {
                portion.quantity = portion.unit.range.clamped(typed)
            }
        }
        .onChange(of: isTyping) { _, typing in
            if !typing { text = portion.quantity.fieldText }
        }
    }

    /// The number, as wide as its digits so the unit sits right after it.
    private var quantityField: some View {
        Text(text.isEmpty ? "0" : text)
            .font(.nfFigure)
            .monospacedDigit()
            .hidden()
            .overlay(alignment: .leading) {
                TextField("Amount", text: $text)
                    .font(.nfFigure)
                    .foregroundStyle(.ink)
                    .monospacedDigit()
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .accessibilityIdentifier("portionAmount")
            }
            .padding(.horizontal, isTyping ? 6 : 0)
            .background(isTyping ? Color.surfaceMuted : Color.clear, in: .rect(cornerRadius: Radius.control))
    }

    /// "cups, cooked" after "1.5"; "servings" after "2".
    private var unitWords: String {
        String(portion.description.dropFirst(portion.quantity.fieldText.count)).trimmingCharacters(in: .whitespaces)
    }

    private var unitMenu: some View {
        Menu {
            ForEach(units) { unit in
                Button {
                    portion = portion.converted(to: unit)
                } label: {
                    if unit == portion.unit {
                        Label(unit.menuTitle, systemImage: "checkmark")
                    } else {
                        Text(unit.menuTitle)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(portion.unit.kind == .serving ? "Servings" : portion.unit.isWeightOrVolume ? portion.unit.name : "Measure")
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .font(.nfLabel)
            .foregroundStyle(.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.surface, in: .capsule)
            .overlay(Capsule().strokeBorder(.border))
        }
        .accessibilityLabel("Unit, \(portion.unit.menuTitle)")
        .accessibilityIdentifier("portionUnit")
        .disabled(units.count < 2)
    }

    private func suggestionText(_ suggestion: Portion) -> String {
        let nutrition = portions.nutrition(for: suggestion)
        return "Fits your day: \(suggestion.description), \(Int(nutrition.calories.rounded())) kcal and \(nutrition.protein.fieldText) g protein."
    }

    private func step(_ direction: Double) {
        isTyping = false
        let unit = portion.unit
        let next = ((portion.quantity / unit.step).rounded() + direction) * unit.step
        portion.quantity = unit.range.clamped(max(next, unit.step))
    }
}

/// "Fits your day: …" with a button that uses it.
private struct SuggestionRow: View {
    let text: String
    let onUse: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "sparkle")
                .font(.footnote)
                .foregroundStyle(Flow.fuel.solid)
            Text(text)
                .font(.nfCaption)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button("Use", action: onUse)
                .font(.nfLabel)
                .foregroundStyle(Flow.fuel.text)
                .accessibilityIdentifier("useSuggestion")
        }
        .padding(10)
        .background(Flow.fuel.subtle, in: .rect(cornerRadius: Radius.control))
        .accessibilityElement(children: .combine)
    }
}
