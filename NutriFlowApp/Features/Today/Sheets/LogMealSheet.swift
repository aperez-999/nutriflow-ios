import SwiftUI

/// Log a meal: search USDA foods to fill the numbers in, or type your own.
struct LogMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let search: (String) async throws -> SearchResults<FoodResult>
    let onSave: (NewMeal) async throws -> Void

    @State private var foodName = ""
    @State private var mealType = Meal.Kind.forHour(Calendar.current.component(.hour, from: .now))
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fats = ""
    @State private var day = Date.now
    @State private var picked: FoodResult?
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canSave: Bool {
        !foodName.trimmingCharacters(in: .whitespaces).isEmpty && calories.number != nil && !isSaving
    }

    var body: some View {
        SheetScaffold(title: "Log a meal", detail: "Search a food, or type what you ate.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                SearchPicker(
                    label: "Food",
                    prompt: "Search foods, e.g. greek yogurt",
                    text: $foodName,
                    search: search,
                    name: \.displayName
                ) { food in
                    FoodResultRow(food: food)
                } onPick: { food in
                    pick(food)
                }

                if picked != nil {
                    Text("Values filled from USDA. Adjust them if your portion is different.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .transition(.nfArrive)
                }

                ChoiceBar(label: "Meal", options: Meal.Kind.allCases, selection: $mealType)

                Grid(horizontalSpacing: 12, verticalSpacing: 16) {
                    GridRow {
                        NumberField(label: "Calories", unit: "kcal", text: $calories, allowsDecimals: false, identifier: "calories")
                        NumberField(label: "Protein", unit: "g", text: $protein, identifier: "protein")
                    }
                    GridRow {
                        NumberField(label: "Carbs", unit: "g", text: $carbs, identifier: "carbs")
                        NumberField(label: "Fat", unit: "g", text: $fats, identifier: "fats")
                    }
                }

                DayPicker(day: $day)
            }
            .animation(.nfBase, value: picked)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Log meal") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveMeal")
            .disabled(!canSave)
        }
    }

    private func pick(_ food: FoodResult) {
        picked = food
        calories = food.nutrition.calories.rounded().fieldText
        protein = food.nutrition.protein.fieldText
        carbs = food.nutrition.carbs.fieldText
        fats = food.nutrition.fats.fieldText
    }

    private func save() {
        guard canSave, let kcal = calories.number else { return }
        isSaving = true
        errorMessage = nil
        let meal = NewMeal(
            date: DayKey(day).storedDate(),
            mealType: mealType,
            foodName: foodName.trimmingCharacters(in: .whitespaces),
            calories: kcal,
            protein: protein.number ?? 0,
            carbs: carbs.number ?? 0,
            fats: fats.number ?? 0
        )
        Task {
            do {
                try await onSave(meal)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

private struct FoodResultRow: View {
    let food: FoodResult

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(food.displayName)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                if let brand = food.brandOwner {
                    Text(brand.capitalized)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(food.nutrition.calories.rounded())) kcal")
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                Text("\(food.nutrition.protein.formatted(.number.precision(.fractionLength(0...1)))) g protein")
                    .font(.nfCaption)
                    .foregroundStyle(Flow.fuel.text)
            }
            .monospacedDigit()
        }
    }
}
