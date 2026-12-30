import SwiftUI

/// A titled group of settings in a panel. Rows are separated with `RowDivider`.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
                .padding(.leading, 4)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .rowGroup()
        }
    }
}

struct RowDivider: View {
    var body: some View { Divider().overlay(Color.border) }
}

/// A setting that opens something: an icon, a title, what it's set to, and a chevron.
struct SettingsRow: View {
    let title: String
    let systemImage: String
    let detail: String?
    var isDestructive = false
    var isWorking = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(isDestructive ? Color.danger : Color.ink)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .nfFont(.headline)
                        .foregroundStyle(isDestructive ? Color.danger : Color.ink)
                    if let detail {
                        Text(detail)
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                }
                Spacer()
                if isWorking {
                    ProgressView()
                } else {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                }
            }
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
    }
}

/// A setting that switches on and off: its title, what it does, and the switch.
struct SettingsToggle: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool
    var tint: Color = Flow.fuel.solid

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                if let detail {
                    Text(detail)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(tint)
        .padding(.vertical, 14)
    }
}
