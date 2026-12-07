import SwiftUI

/// Fixes a logged food: its name, its meal, how much, or its numbers.
struct EditMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    let onSave: (MealChange) async throws -> Void

    @State private var name: String
    @State private var kind: Meal.Kind
    @State private var amount = 1.0
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fats: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    private static let amounts: [Double] = [0.5, 1, 1.5, 2]

    init(meal: Meal, onSave: @escaping (MealChange) async throws -> Void) {
        self.meal = meal
        self.onSave = onSave
        _name = State(initialValue: meal.foodName)
        _kind = State(initialValue: meal.mealType)
        _calories = State(initialValue: Self.text(meal.calories, decimals: false))
        _protein = State(initialValue: Self.text(meal.protein))
        _carbs = State(initialValue: Self.text(meal.carbs))
        _fats = State(initialValue: Self.text(meal.fats))
    }

    private var change: MealChange? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let kcal = Double(calories) else { return nil }
        var change = MealChange()
        if trimmed != meal.foodName { change.foodName = trimmed }
        if kind != meal.mealType { change.mealType = kind }
        func number(_ text: String, _ old: Double) -> Double? {
            let value = Double(text.replacingOccurrences(of: ",", with: ".")) ?? 0
            return abs(value - old) >= 0.05 ? value : nil
        }
        change.calories = number(String(kcal), meal.calories)
        change.protein = number(protein, meal.protein)
        change.carbs = number(carbs, meal.carbs)
        change.fats = number(fats, meal.fats)
        // The extras aren't shown here; a new amount scales them with the rest.
        if amount != 1 {
            change.fiber = meal.fiber.map { ($0 * amount * 10).rounded() / 10 }
            change.sugar = meal.sugar.map { ($0 * amount * 10).rounded() / 10 }
            change.sodium = meal.sodium.map { ($0 * amount).rounded() }
        }
        return change
    }

    var body: some View {
        SheetScaffold(title: "Edit food", detail: nil) {
            VStack(alignment: .leading, spacing: 24) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                FormField(label: "Name") {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.sentences)
                        .accessibilityIdentifier("editFoodName")
                }
                HStack {
                    Text("Meal")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    Spacer()
                    Picker("Meal", selection: $kind) {
                        ForEach(Meal.Kind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .tint(.ink)
                    .accessibilityIdentifier("editFoodMeal")
                }
                ChoiceBar(label: "Amount", options: Self.amounts, selection: $amount, title: Self.amountTitle)
                    .onChange(of: amount) { scale(to: $1) }
                MacroFields(calories: $calories, protein: $protein, carbs: $carbs, fats: $fats)
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(change == nil || change == MealChange() || isSaving)
            .accessibilityIdentifier("saveEditedFood")
        }
    }

    /// Scales the logged numbers, so "I had two, not one" is one tap.
    private func scale(to factor: Double) {
        calories = Self.text(meal.calories * factor, decimals: false)
        protein = Self.text(meal.protein * factor)
        carbs = Self.text(meal.carbs * factor)
        fats = Self.text(meal.fats * factor)
    }

    private func save() {
        guard let change else { return }
        errorMessage = nil
        isSaving = true
        Task {
            do {
                try await onSave(change)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isSaving = false
        }
    }

    private static func amountTitle(_ factor: Double) -> String {
        switch factor {
        case 0.5: "½×"
        case 1.5: "1½×"
        default: "\(Int(factor))×"
        }
    }

    private static func text(_ value: Double, decimals: Bool = true) -> String {
        decimals ? ((value * 10).rounded() / 10).fieldText : String(Int(value.rounded()))
    }
}
