import SwiftUI

/// The layout every quick-action sheet shares: a title, one line on what it is for, the form,
/// and the primary action pinned above the keyboard.
struct SheetScaffold<Content: View, Action: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var detail: String?
    @ViewBuilder let content: Content
    @ViewBuilder let action: Action

    var body: some View {
        NavigationStack {
            ScrollView {
                // A form sits closer to its title than a screen's sections do, so more of it
                // stays above the keyboard.
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .nfFont(.title)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        if let detail {
                            Text(detail)
                                .nfFont(.body)
                                .foregroundStyle(.inkMuted)
                        }
                    }
                    content
                }
                .padding(.horizontal, Space.page)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.canvas)
            .safeAreaInset(edge: .bottom) {
                action
                    .padding(.horizontal, Space.page)
                    .padding(.top, 12)
                    .padding(.bottom, 8)
                    .background(.canvas)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.ink)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(16)
    }
}
