import SwiftUI

/// A labelled set of chips that wrap.
struct ChipGroup<Chips: View>: View {
    let label: String
    @ViewBuilder let chips: Chips

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .nfFont(.label)
                .foregroundStyle(.ink)
            FlowLayout(spacing: 8) { chips }
        }
    }
}

/// A chip that is on or off: filled with ink when on.
struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .nfFont(.label)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .accentFill(.capsule, isOn: isOn)
                .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.nfFast, value: isOn)
    }
}
