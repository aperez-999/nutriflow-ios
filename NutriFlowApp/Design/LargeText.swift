import SwiftUI

/// A row that becomes a column at the accessibility text sizes, where side by side would split
/// words and cut numbers off.
struct AdaptiveRow<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat = 12
    @ViewBuilder let content: Content

    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let layout = size.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: min(spacing, 8)))
            : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        // Stacked, each line at its full height: nothing squeezed, no gaps stretched.
        layout { content }.fixedSize(horizontal: false, vertical: size.isAccessibilitySize)
    }
}

extension View {
    /// Holds text to so many lines, except at the accessibility sizes, where it takes what it needs.
    func compactLineLimit(_ lines: Int) -> some View { modifier(CompactLineLimit(lines: lines)) }
}

private struct CompactLineLimit: ViewModifier {
    let lines: Int
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content.lineLimit(size.isAccessibilitySize ? nil : lines)
    }
}
