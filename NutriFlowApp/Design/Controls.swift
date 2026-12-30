import SwiftUI

/// A row of attached choices with radio semantics (the website's `RatingScale`). Selected
/// choices fill with ink, or with a flow's subtle tint when the choice is that flow's data.
struct ChoiceBar<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    var title: (Value) -> String
    var flow: Flow?
    var lowLabel: String?
    var highLabel: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.themeAccent) private var accent

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                Spacer()
                if let lowLabel, let highLabel {
                    Text("\(lowLabel) to \(highLabel)")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
            }
            // Choices share the width. From the larger text sizes up, choices that don't fit
            // scroll sideways at full size instead of shrinking or cutting words off.
            Group {
                if dynamicTypeSize >= .xxLarge {
                    ViewThatFits(in: .horizontal) {
                        bar
                        ScrollView(.horizontal, showsIndicators: false) { bar.fixedSize() }
                    }
                } else {
                    bar
                }
            }
            .animation(.nfFast, value: selection)
            .sensoryFeedback(.selection, trigger: selection)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
        }
    }

    private var bar: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.element) { index, option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .nfFont(isSelected ? .headline : .label)
                        .foregroundStyle(isSelected ? selectedText : Color.inkMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isSelected ? selectedFill : Color.clear)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(option))
                .accessibilityAddTraits(isSelected ? [.isSelected, .isButton] : .isButton)
                if index < options.count - 1 {
                    Rectangle().fill(.border).frame(width: 1)
                }
            }
        }
        .background(.themeSurface)
        .clipShape(.rect(cornerRadius: Radius.control))
        .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
    }

    private var selectedFill: Color { flow?.subtle ?? accent ?? .ink }
    private var selectedText: Color { flow?.text ?? .onAccent(accent) }
}

extension ChoiceBar where Value: RawRepresentable, Value.RawValue == String {
    init(label: String, options: [Value], selection: Binding<Value>, flow: Flow? = nil) {
        self.init(label: label, options: options, selection: selection, title: \.rawValue, flow: flow)
    }
}

extension ChoiceBar where Value == Int {
    /// A 1-to-5 rating.
    init(rating label: String, selection: Binding<Int>, flow: Flow, low: String, high: String) {
        self.init(label: label, options: Array(1...5), selection: selection, title: String.init,
                  flow: flow, lowLabel: low, highLabel: high)
    }
}

/// A number typed with the number pad, with its unit inside the field.
struct NumberField: View {
    let label: String
    let unit: String
    @Binding var text: String
    var allowsDecimals = true
    var identifier: String?

    @FocusState private var isFocused: Bool

    var body: some View {
        FormField(label: label, isFocused: isFocused) {
            HStack(spacing: 6) {
                TextField(label, text: $text, prompt: .placeholder("0"))
                    .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                    .focused($isFocused)
                    .accessibilityIdentifier(identifier ?? label)
                Text(unit)
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
            }
        }
    }
}

/// A round plus or minus button.
struct StepButton: View {
    let systemImage: String
    let label: String
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.ink)
                .frame(width: 44, height: 44)
                .background(.themeSurface, in: .circle)
                .overlay(Circle().strokeBorder(.border))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }
}

/// Which day a log belongs to: today by default.
/// A filled chip that opens a short menu of choices: "Lunch ⌄". For the one or two settings
/// a form needs that most people leave alone.
struct MenuChip<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.self) { Text(title($0)).tag($0) }
            }
        } label: {
            HStack(spacing: 4) {
                Text(title(selection)).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold))
            }
            .nfFont(.label)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .accentFill(.capsule)
        }
        .accessibilityLabel("\(label), \(title(selection))")
    }
}

/// The day something is logged for, as a compact chip.
struct DayChip: View {
    @Binding var day: Date
    /// Meals can be planned up to two weeks ahead; workouts are logged when done.
    var allowsFuture = false

    var body: some View {
        DatePicker("Day", selection: $day, in: ...(allowsFuture ? Date.now.addingTimeInterval(14 * 86_400) : .now),
                   displayedComponents: .date)
            .labelsHidden()
            .tint(.ink)
    }
}

extension String {
    /// The number typed in a field, accepting a comma as the decimal separator.
    var number: Double? {
        let trimmed = trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        return trimmed.isEmpty ? nil : Double(trimmed)
    }
}
