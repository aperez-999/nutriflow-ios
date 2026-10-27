import SwiftUI

/// The layout every quick-action sheet shares: a title, one line on what it is for, the form,
/// and the primary action pinned above the keyboard.
struct SheetScaffold<Content: View, Action: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let detail: String
    @ViewBuilder let content: Content
    @ViewBuilder let action: Action

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.nfTitle)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(detail)
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                    }
                    content
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.canvas)
            .safeAreaInset(edge: .bottom) {
                action
                    .padding(.horizontal, 20)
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
