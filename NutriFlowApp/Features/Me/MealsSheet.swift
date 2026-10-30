import SwiftUI

/// The day's meals: rename them, add up to six, or remove one. A renamed meal keeps what was
/// logged under it, here and on the website.
struct MealsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: ([String]) async throws -> Void

    private struct Row: Identifiable, Equatable {
        let id = UUID()
        var name: String
    }

    @State private var rows: [Row]
    @State private var isSaving = false
    @State private var errorMessage: String?

    static let maximum = 6

    init(meals: [String], onSave: @escaping ([String]) async throws -> Void) {
        _rows = State(initialValue: meals.map { Row(name: $0) })
        self.onSave = onSave
    }

    private var names: [String] { rows.map { $0.name.trimmingCharacters(in: .whitespaces) } }

    private var problem: String? {
        if names.contains(where: \.isEmpty) { return "Every meal needs a name." }
        if Set(names.map { $0.lowercased() }).count != names.count { return "Two meals have the same name." }
        return nil
    }

    var body: some View {
        SheetScaffold(title: "Meals", detail: "The sections of your food diary, in order. Rename them to fit your day.") {
            VStack(alignment: .leading, spacing: Space.group) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        HStack(spacing: 12) {
                            TextField("Meal name", text: name(at: index), prompt: .placeholder("Meal name"))
                                .font(.nfHeadline)
                                .foregroundStyle(.ink)
                                .accessibilityIdentifier("mealName-\(index)")
                            if rows.count > 1 {
                                Button { rows.removeAll { $0.id == row.id } } label: {
                                    Image(systemName: "minus.circle")
                                        .font(.system(size: 18))
                                        .foregroundStyle(.inkMuted)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Remove \(row.name)")
                            }
                        }
                        .frame(minHeight: 52)
                        if row != rows.last { RowDivider() }
                    }
                }
                .padding(.horizontal, 16)
                .background(.surface, in: .rect(cornerRadius: Radius.panel))
                .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.border))

                if rows.count < Self.maximum {
                    Button { rows.append(Row(name: "")) } label: {
                        Label("Add a meal", systemImage: "plus")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("addMeal")
                }
                Text(problem ?? "Up to \(Self.maximum). Removing one keeps its foods; they show at the end of that day.")
                    .font(.nfCaption)
                    .foregroundStyle(problem == nil ? Color.inkMuted : Color.danger)
            }
            .animation(.nfBase, value: rows)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving || problem != nil)
            .accessibilityIdentifier("saveMeals")
        }
    }

    /// Row `index`'s name, at most 30 characters.
    private func name(at index: Int) -> Binding<String> {
        Binding {
            rows.indices.contains(index) ? rows[index].name : ""
        } set: { text in
            if rows.indices.contains(index) { rows[index].name = String(text.prefix(30)) }
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(names)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}
