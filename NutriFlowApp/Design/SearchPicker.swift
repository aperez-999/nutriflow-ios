import SwiftUI

/// A text field that searches as you type (after a short pause) and lists matches under it.
/// Picking one fills the field with its name; typing something else keeps what you typed.
struct SearchPicker<Item: Identifiable & Equatable & Decodable, Row: View, Top: View, Accessory: View>: View {
    /// What the field is, said to VoiceOver; shown above it only when `showsLabel`.
    let label: String
    var showsLabel = true
    let prompt: String
    @Binding var text: String
    let search: (String) async throws -> SearchResults<Item>
    let name: (Item) -> String
    /// At the end of the field, such as a scan button.
    @ViewBuilder var accessory: () -> Accessory
    /// Shown between the field and the results, such as matches of your own.
    @ViewBuilder var top: () -> Top
    @ViewBuilder let row: (Item) -> Row
    let onPick: (Item) -> Void

    @State private var results: [Item] = []
    @State private var note: String?
    /// The query spelled right, when it looked misspelled: its results are shown with it.
    @State private var correction: String?
    @State private var isSearching = false
    /// The text a pick put in the field, which shouldn't trigger another search.
    @State private var pickedText: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FormField(label: showsLabel ? label : "", isFocused: isFocused) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.inkMuted)
                        .accessibilityHidden(true)
                    TextField(label, text: $text, prompt: .placeholder(prompt))
                        .focused($isFocused)
                        .submitLabel(.search)
                        .accessibilityIdentifier("search")
                    if isSearching {
                        ProgressView().controlSize(.small)
                    } else {
                        accessory()
                    }
                }
            }

            top()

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
                .background(.themeSurface, in: .rect(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
                .transition(.nfArrive)
            }

            if let correction {
                Button {
                    text = correction
                } label: {
                    (Text("Did you mean ").foregroundStyle(.inkMuted) + Text(correction).foregroundStyle(.ink).underline())
                        .nfFont(.caption)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("didYouMean")
                .transition(.opacity)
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
            correction = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }

        isSearching = true
        defer { isSearching = false }
        do {
            var found = try await search(query)
            guard !Task.isCancelled else { return }
            // Few matches: try the words spelled right, and show those matches after.
            var fixed: String?
            if found.items.count < 3, let spelled = SpellFix.corrected(query),
               let more = try? await search(spelled), !more.items.isEmpty {
                guard !Task.isCancelled else { return }
                let names = Set(found.items.map { name($0).lowercased() })
                found = SearchResults(items: found.items + more.items.filter { !names.contains(name($0).lowercased()) },
                                      message: nil)
                fixed = spelled
            }
            results = Array(found.items.prefix(6))
            correction = fixed
            note = found.message ?? (found.items.isEmpty ? "No matches. You can still log it by typing the numbers." : nil)
        } catch {
            guard !Task.isCancelled else { return }
            results = []
            correction = nil
            note = (error as? APIError)?.message ?? APIError.genericMessage
        }
    }
}
