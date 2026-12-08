import SwiftUI

/// Today's weight, typed in the user's units.
struct WeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    let current: Double?
    /// A past day's weigh-in being fixed; nil for today's.
    var day: DayKey? = nil
    let onSave: (Double) async throws -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var text = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var units: UnitSystem { UnitSystem(rawValue: system) ?? .metric }

    /// Starts on today's weight, if there is one (set once: the sheet appears again as it resizes).
    init(current: Double?, day: DayKey? = nil, onSave: @escaping (Double) async throws -> Void) {
        self.current = current
        self.day = day
        self.onSave = onSave
        _text = State(initialValue: current.map { WeightUnit.typed(fromKilograms: $0, system: .current).fieldText } ?? "")
    }

    var body: some View {
        SheetScaffold(title: day.map { "Weight, \($0.startDate().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))" } ?? "Today’s weight",
                      detail: day == nil ? "Mornings, before breakfast, are the most even." : nil) {
            VStack(alignment: .leading, spacing: 16) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                NumberField(label: "Weight", unit: units == .us ? "lb" : "kg", text: $text, identifier: "weightField")
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving || (text.number ?? 0) <= 0)
            .accessibilityIdentifier("saveWeight")
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let typed = text.number, typed > 0 else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave((WeightUnit.kilograms(from: typed, system: units) * 10).rounded() / 10)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}
