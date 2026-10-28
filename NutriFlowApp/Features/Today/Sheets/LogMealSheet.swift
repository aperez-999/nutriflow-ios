import SwiftUI

/// Log a meal: one of your usual foods again, a barcode, a USDA search, a description in your
/// own words, or your own numbers.
struct LogMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// The foods logged most often, newest version of each.
    let usualFoods: [Meal]
    /// What is left of today's calories and protein, for "fits your day".
    let left: Nutrition
    let search: (String) async throws -> SearchResults<FoodResult>
    let estimate: (String) async throws -> MealEstimate
    /// Closes this sheet and opens the barcode scanner.
    let onScan: () -> Void
    let onSave: (NewMeal) async throws -> Void

    @State private var foodName = ""
    @State private var mealType: Meal.Kind
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fats = ""
    @State private var day = Date.now
    @State private var picked: FoodResult?
    @State private var portion = Portion(unit: .gram, quantity: 100)
    @State private var describing = false
    /// The name an estimate filled in, while the form still shows it.
    @State private var describedFrom: String?
    @State private var isSaving = false
    @State private var errorMessage: String?

    /// Starts on `initialKind` (from a meal's "+"), or the meal that fits the time of day.
    init(initialKind: Meal.Kind? = nil, initialDay: DayKey? = nil, usualFoods: [Meal], left: Nutrition,
         search: @escaping (String) async throws -> SearchResults<FoodResult>,
         estimate: @escaping (String) async throws -> MealEstimate,
         onScan: @escaping () -> Void, onSave: @escaping (NewMeal) async throws -> Void) {
        self.usualFoods = usualFoods
        self.left = left
        self.search = search
        self.estimate = estimate
        self.onScan = onScan
        self.onSave = onSave
        _mealType = State(initialValue: initialKind ?? .forHour(Calendar.current.component(.hour, from: .now)))
        _day = State(initialValue: initialDay?.storedDate() ?? .now)
    }

    private var canSave: Bool {
        !foodName.trimmingCharacters(in: .whitespaces).isEmpty && calories.number != nil && !isSaving
    }

    private var showsUsualFoods: Bool {
        !usualFoods.isEmpty && foodName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        SheetScaffold(title: "Log a meal", detail: "Search a food, scan it, or describe it in your own words.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                HStack(spacing: 10) {
                    Button(action: onScan) {
                        Label("Scan", systemImage: "barcode.viewfinder")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    Button { describing = true } label: {
                        Label("Describe it", systemImage: "text.bubble")
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("describeMeal")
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
                    picked = food
                    portion = food.portions.defaultPortion()
                    fill(with: food.portions.nutrition(for: portion))
                    describedFrom = nil
                }

                if showsUsualFoods {
                    UsualFoodsList(foods: usualFoods, onPick: fill(from:), onLogAgain: logAgain)
                        .transition(.nfArrive)
                }

                if let picked {
                    VStack(alignment: .leading, spacing: 8) {
                        PortionPicker(portions: picked.portions, portion: $portion,
                                      left: DayKey(day) == DayKey(.now) ? left : nil)
                        Text("Values filled from USDA. Adjust them if your portion is different.")
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                    }
                    .transition(.nfArrive)
                    .onChange(of: portion) { fill(with: picked.portions.nutrition(for: portion)) }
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

                if describedFrom != nil, describedFrom == foodName {
                    Text("Estimated from your description. Change any number that looks off before logging.")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .transition(.nfArrive)
                }

                DayPicker(day: $day, allowsFuture: true)
            }
            .animation(.nfBase, value: picked)
            .sheet(isPresented: $describing) {
                DescribeMealSheet(estimate: estimate) { name, nutrition in
                    picked = nil
                    foodName = name
                    fill(with: nutrition)
                    describedFrom = name
                }
            }
            .animation(.nfBase, value: showsUsualFoods)
            .errorFeedback(errorMessage)
            .onChange(of: foodName) {
                // Typing a different name means it's no longer the picked food.
                if let picked, foodName != picked.displayName { self.picked = nil }
            }
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Log meal") }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveMeal")
            .disabled(!canSave)
        }
    }

    private func fill(with nutrition: Nutrition) {
        calories = nutrition.calories.rounded().fieldText
        protein = nutrition.protein.fieldText
        carbs = nutrition.carbs.fieldText
        fats = nutrition.fats.fieldText
    }

    /// A usual food fills the form, to adjust before logging.
    private func fill(from meal: Meal) {
        foodName = meal.foodName
        fill(with: Nutrition(calories: meal.calories, protein: meal.protein, carbs: meal.carbs, fats: meal.fats))
    }

    /// "+" on a usual food logs it again straight away, as this meal, on the chosen day.
    private func logAgain(_ meal: Meal) {
        submit(NewMeal(again: meal, as: mealType, on: DayKey(day)))
    }

    private func save() {
        guard canSave, let kcal = calories.number else { return }
        submit(NewMeal(
            date: DayKey(day).storedDate(),
            mealType: mealType,
            foodName: foodName.trimmingCharacters(in: .whitespaces),
            calories: kcal,
            protein: protein.number ?? 0,
            carbs: carbs.number ?? 0,
            fats: fats.number ?? 0
        ))
    }

    private func submit(_ meal: NewMeal) {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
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

/// "Your usual foods": tap one to fill the form, or + to log it again now.
private struct UsualFoodsList: View {
    let foods: [Meal]
    let onPick: (Meal) -> Void
    let onLogAgain: (Meal) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your usual foods")
                .font(.nfLabel)
                .foregroundStyle(.ink)
            VStack(spacing: 0) {
                ForEach(foods) { meal in
                    HStack(spacing: 12) {
                        Button { onPick(meal) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meal.foodName)
                                    .font(.nfLabel)
                                    .foregroundStyle(.ink)
                                    .lineLimit(2)
                                Text("\(Int(meal.calories.rounded())) kcal, \(meal.protein.fieldText) g protein")
                                    .font(.nfCaption)
                                    .foregroundStyle(.inkMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Button { onLogAgain(meal) } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.onInk)
                                .frame(width: 32, height: 32)
                                .background(.ink, in: .circle)
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Log \(meal.foodName) again")
                    }
                    .padding(.leading, 12)
                    .padding(.trailing, 4)
                    .padding(.vertical, 4)
                    if meal != foods.last {
                        Divider().overlay(Color.border)
                    }
                }
            }
            .background(.surface, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(.border))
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
                    Text(brand.titleCasedIfShouting)
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            // Per serving when the label has one, otherwise per 100 g, and say which.
            let portion = food.portions.defaultPortion()
            let nutrition = food.portions.nutrition(for: portion)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(nutrition.calories.rounded())) kcal")
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                Text("\(nutrition.protein.fieldText) g protein, \(portion.description)")
                    .font(.nfCaption)
                    .foregroundStyle(Flow.fuel.text)
            }
        }
    }
}
