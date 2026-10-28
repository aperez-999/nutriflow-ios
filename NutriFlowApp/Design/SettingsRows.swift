import SwiftUI

/// A titled group of settings in a panel. Rows are separated with `RowDivider`.
struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.nfLabel)
                .foregroundStyle(.inkMuted)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .background(.surface, in: .rect(cornerRadius: Radius.panel))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.border))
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
                        .font(.nfHeadline)
                        .foregroundStyle(isDestructive ? Color.danger : Color.ink)
                    if let detail {
                        Text(detail)
                            .font(.nfCaption)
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
                }
            }
            .padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityHint(detail ?? "")
    }
}
