import SwiftUI

/// How much was eaten: a number (typed, or stepped with − and +) of a unit picked from the
/// food's own: its serving, household measures like "cup, cooked", or grams and ounces.
/// Under it, the common amounts one tap away, and with what's left of today (and suggestions
/// on), the amount that fits.
struct PortionPicker: View {
    let portions: FoodPortions
    @Binding var portion: Portion
    /// What is left of today's calories and protein; nil when not logging for today.
    var left: Nutrition?

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @AppStorage(Suggestions.storageKey) private var suggestionsOn = true
    @State private var text = ""
    @FocusState private var isTyping: Bool

    private var units: [PortionUnit] { portions.units(for: UnitSystem(rawValue: system) ?? .metric) }

    private var suggestion: Portion? {
        guard let left, suggestionsOn,
              let fit = PortionSuggestion.suggest(portions, in: portion.unit, left: left,
                                                  hour: Calendar.current.component(.hour, from: .now)) else { return nil }
        // Only an amount someone would eat: between half and two and a half of a usual portion.
        let usual = portions.nutrition(for: portions.defaultPortion(for: UnitSystem(rawValue: system) ?? .metric)).calories
        let calories = portions.nutrition(for: fit).calories
        guard usual > 0, calories >= usual * 0.5, calories <= usual * 2.5 else { return nil }
        return fit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Amount")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                Spacer()
                unitMenu
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        quantityField
                        Text(unitWords)
                            .nfFont(.body)
                            .foregroundStyle(.ink)
                            .lineLimit(2)
                    }
                    if let equivalent = portions.equivalent(of: portion) {
                        Text(equivalent)
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                }
                Spacer(minLength: 8)
                StepButton(systemImage: "minus", label: "Less", isEnabled: portion.quantity > portion.unit.range.lowerBound) { step(-1) }
                StepButton(systemImage: "plus", label: "More", isEnabled: portion.quantity < portion.unit.range.upperBound) { step(1) }
            }

            quickAmounts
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
            .nfFont(.figure)
            .monospacedDigit()
            .hidden()
            .overlay(alignment: .leading) {
                TextField("Amount", text: $text)
                    .nfFont(.figure)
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
            .nfFont(.label)
            .foregroundStyle(.ink)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(.themeSurface, in: .capsule)
            .overlay(Capsule().strokeBorder(.border))
        }
        .accessibilityLabel("Unit, \(portion.unit.menuTitle)")
        .accessibilityIdentifier("portionUnit")
        .disabled(units.count < 2)
    }

    /// One of the food's serving and measures, and a round weight or volume: "1 cup, cooked",
    /// "100 g". Two at most, and never the same amount twice.
    private var common: [Portion] {
        var picks = units.filter { $0.kind == .serving || $0.kind == .measure }.prefix(2).map { Portion(unit: $0, quantity: 1) }
        let us = UnitSystem(rawValue: system) == .us
        let round: Portion? = if units.contains(.gram) || units.contains(.ounce) {
            us ? Portion(unit: .ounce, quantity: 4) : Portion(unit: .gram, quantity: 100)
        } else if units.contains(.millilitre) || units.contains(.fluidOunce) {
            us ? Portion(unit: .fluidOunce, quantity: 8) : Portion(unit: .millilitre, quantity: 250)
        } else { nil }
        if let round { picks.append(round) }
        return picks
    }

    /// The amounts one tap away; the one in use is marked.
    @ViewBuilder private var quickAmounts: some View {
        let suggested = suggestion.flatMap { s in common.contains(s) ? nil : s }
        if common.count + (suggested == nil ? 0 : 1) > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if let suggested {
                        AmountChip(caption: "Fits today", amount: suggested.description, isOn: suggested == portion) { portion = suggested }
                            .accessibilityIdentifier("useSuggestion")
                    }
                    ForEach(common, id: \.self) { pick in
                        AmountChip(caption: nil, amount: pick.description, isOn: pick == portion) { portion = pick }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
        }
    }

    private func step(_ direction: Double) {
        isTyping = false
        let unit = portion.unit
        let next = ((portion.quantity / unit.step).rounded() + direction) * unit.step
        portion.quantity = unit.range.clamped(max(next, unit.step))
    }
}

/// An amount to tap: "1 cup, cooked", or with a word before it, "Fits today 150 g".
private struct AmountChip: View {
    let caption: String?
    let amount: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let caption {
                    Text(caption).foregroundStyle(Flow.fuel.text)
                }
                Text(amount).foregroundStyle(.ink)
            }
            .nfFont(.label)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(isOn ? Color.surfaceMuted : Color.clear, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(isOn ? Color.borderStrong : Color.border))
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel([caption, amount].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
