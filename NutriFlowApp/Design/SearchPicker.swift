import SwiftUI

/// A text field that searches as you type (after a short pause) and lists matches under it.
/// Picking one fills the field with its name; typing something else keeps what you typed.
struct SearchPicker<Item: Identifiable & Equatable & Decodable, Row: View>: View {
    let label: String
    let prompt: String
    @Binding var text: String
    let search: (String) async throws -> SearchResults<Item>
    let name: (Item) -> String
    @ViewBuilder let row: (Item) -> Row
    let onPick: (Item) -> Void

    @State private var results: [Item] = []
    @State private var note: String?
    @State private var isSearching = false
    /// The text a pick put in the field, which shouldn't trigger another search.
    @State private var pickedText: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormField(label: label, isFocused: isFocused) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                    TextField(label, text: $text, prompt: .placeholder(prompt))
                        .focused($isFocused)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .accessibilityIdentifier("search")
                    if isSearching {
                        ProgressView().controlSize(.small)
                    }
                }
            }

            if !results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(results) { item in
                        Button {
                            pickedText = name(item)
                            text = name(item)
                            results = []
                            isFocused = false
                            onPick(item)
                        } label: {
                            row(item)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        if item != results.last {
                            Divider().overlay(Color.border)
                        }
                    }
                }
                .background(.surface, in: .rect(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
                .transition(.nfArrive)
            }

            if let note {
                Text(note)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
        .animation(.nfBase, value: results)
        .task(id: text) { await runSearch() }
    }

    private func runSearch() async {
        let query = text.trimmingCharacters(in: .whitespaces)
        // Only search what's being typed: text filled in by a pick or a usual food isn't a query.
        guard isFocused, query.count >= 2, query != pickedText else {
            results = []
            note = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }

        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await search(query)
            guard !Task.isCancelled else { return }
            results = Array(found.items.prefix(6))
            note = found.message ?? (found.items.isEmpty ? "No matches. You can still log it by typing the numbers." : nil)
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            note = (error as? APIError)?.message ?? APIError.genericMessage
        }
    }
}
