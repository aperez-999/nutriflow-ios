import SwiftUI

/// Fixes a logged food: its name, its meal, how much, or its numbers. The amount uses the same
/// picker as adding a food (servings, grams, ounces, millilitres...), and a new amount
/// recalculates the numbers; numbers typed after that are kept as typed. A food logged without
/// a weight can be given one, and from then on it changes by weight too.
struct EditMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    let onSave: (MealChange) async throws -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var name: String
    @State private var kind: Meal.Kind
    /// What was logged weighed, in grams (or ml): from the log, or given here.
    @State private var baseGrams: Double?
    @State private var portion: Portion
    /// The amount as the sheet opened with it, rounded for reading; it stands for "as logged".
    @State private var startPortion: Portion
    @State private var calories: String
    @State private var protein: String
    @State private var carbs: String
    @State private var fats: String
    @State private var addingWeight = false
    @State private var loggedWeightText = ""
    @State private var loggedWeightUnit = FoodAmountUnit.starting(drink: false)
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(meal: Meal, onSave: @escaping (MealChange) async throws -> Void) {
        self.meal = meal
        self.onSave = onSave
        _name = State(initialValue: meal.foodName)
        _kind = State(initialValue: meal.mealType)
        let grams = (meal.grams ?? 0) > 0 ? meal.grams : nil
        _baseGrams = State(initialValue: grams)
        let start = Self.startingPortion(grams: grams, drink: meal.unit == "ml", system: .current)
        _portion = State(initialValue: start)
        _startPortion = State(initialValue: start)
        _calories = State(initialValue: Self.text(meal.calories, decimals: false))
        _protein = State(initialValue: Self.text(meal.protein))
        _carbs = State(initialValue: Self.text(meal.carbs))
        _fats = State(initialValue: Self.text(meal.fats))
    }

    /// The food as logged, measured the ways the add-food picker measures: by its weight when
    /// known, otherwise as servings of what was logged.
    private var portions: FoodPortions {
        let unit = savedUnit
        guard let baseGrams else {
            return FoodPortions(unit: unit, per100: nil,
                                serving: .init(label: "as logged", amount: nil, nutrition: meal.nutrition))
        }
        return FoodPortions(unit: unit, per100: meal.nutrition.scaled(by: 100 / baseGrams),
                            serving: .init(label: "as logged (\(baseGrams.fieldText) \(unit))", amount: baseGrams, nutrition: meal.nutrition))
    }

    /// The amount picked, as a share of what was logged.
    private var factor: Double {
        if portion == startPortion { return 1 }
        if let size = portion.unit.size, let baseGrams, baseGrams > 0 { return portion.quantity * size / baseGrams }
        return portion.quantity
    }

    /// "g", or "ml" for a drink or something weighed by volume.
    private var savedUnit: String {
        if let unit = meal.unit { return unit }
        return [.millilitre, .fluidOunce, .cup].contains(loggedWeightUnit) ? "ml" : "g"
    }

    private var change: MealChange? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let kcal = Double(calories), factor > 0 else { return nil }
        var change = MealChange()
        if trimmed != meal.foodName { change.foodName = trimmed }
        if kind != meal.mealType { change.mealType = kind }
        func number(_ value: Double, _ old: Double) -> Double? { abs(value - old) >= 0.05 ? value : nil }
        func typed(_ text: String) -> Double { text.number ?? 0 }
        change.calories = number(kcal, meal.calories)
        change.protein = number(typed(protein), meal.protein)
        change.carbs = number(typed(carbs), meal.carbs)
        change.fats = number(typed(fats), meal.fats)
        let moved = abs(factor - 1) > 0.001
        if moved {
            // The extras aren't shown here; a new amount scales them with the rest.
            change.fiber = meal.fiber.map { ($0 * factor * 10).rounded() / 10 }
            change.sugar = meal.sugar.map { ($0 * factor * 10).rounded() / 10 }
            change.sodium = meal.sodium.map { ($0 * factor).rounded() }
        }
        // The weight, when it changed or was given here.
        if let baseGrams, moved || meal.grams == nil {
            change.grams = (baseGrams * factor * 10).rounded() / 10
            change.unit = savedUnit
        }
        return change
    }

    var body: some View {
        SheetScaffold(title: "Edit food") {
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
                VStack(alignment: .leading, spacing: 8) {
                    PortionPicker(portions: portions, portion: $portion)
                        .onChange(of: portion) { recalculate() }
                    if baseGrams == nil && !addingWeight {
                        Button("Add its weight to change it in g, oz or ml") {
                            withAnimation(.nfExpand) { addingWeight = true }
                        }
                        .nfFont(.caption)
                        .foregroundStyle(.ink)
                        .underline()
                        .frame(minHeight: 32)
                        .accessibilityIdentifier("addFoodWeight")
                    }
                }
                if addingWeight && baseGrams == nil {
                    loggedWeightField
                        .transition(.nfArrive)
                }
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

    /// What the logged amount weighed, once; then the amount above changes by weight. "Use"
    /// sits beside the field so the keyboard never hides it.
    private var loggedWeightField: some View {
        HStack(alignment: .bottom, spacing: 8) {
            NumberField(label: "What you logged weighed", unit: loggedWeightUnit.rawValue,
                        text: $loggedWeightText, identifier: "loggedWeight")
            Menu {
                Picker("Unit", selection: $loggedWeightUnit) {
                    ForEach(FoodAmountUnit.measured) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink)
                    .frame(width: 36, height: 48)
            }
            .accessibilityLabel("Unit, \(loggedWeightUnit.rawValue)")
            Button("Use", action: useLoggedWeight)
                .nfFont(.label)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .accentFill(.capsule, isOn: (loggedWeightText.number ?? 0) > 0)
                .overlay(Capsule().strokeBorder(.border))
                .buttonStyle(.plain)
                .disabled((loggedWeightText.number ?? 0) <= 0)
                .accessibilityIdentifier("useLoggedWeight")
        }
    }

    private func useLoggedWeight() {
        guard let typed = loggedWeightText.number, typed > 0, let size = loggedWeightUnit.size else { return }
        withAnimation(.nfExpand) {
            baseGrams = typed * size
            addingWeight = false
            // The weight as typed, in the unit it was typed in.
            portion = Portion(unit: Self.portionUnit(for: loggedWeightUnit), quantity: typed)
            startPortion = portion
        }
    }

    private func recalculate() {
        let now = portion == startPortion ? meal.nutrition : portions.nutrition(for: portion)
        calories = Self.text(now.calories, decimals: false)
        protein = Self.text(now.protein)
        carbs = Self.text(now.carbs)
        fats = Self.text(now.fats)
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

    /// The logged weight in the user's first unit, rounded to what reads well (whole grams,
    /// tenths of an ounce), or one serving of what was logged when its weight isn't known.
    private static func startingPortion(grams: Double?, drink: Bool, system: UnitSystem) -> Portion {
        guard let grams else {
            return Portion(unit: PortionUnit(kind: .serving, name: "as logged", size: nil), quantity: 1)
        }
        let unit: PortionUnit = switch (system, drink) {
        case (.us, false): .ounce
        case (.us, true): .fluidOunce
        case (.metric, false): .gram
        case (.metric, true): .millilitre
        }
        let exact = grams / (unit.size ?? 1)
        let rounded = unit.kind == .gram || unit.kind == .millilitre ? exact.rounded() : (exact * 10).rounded() / 10
        return Portion(unit: unit, quantity: max(rounded, unit.range.lowerBound))
    }

    private static func portionUnit(for unit: FoodAmountUnit) -> PortionUnit {
        switch unit {
        case .ounce: .ounce
        case .millilitre: .millilitre
        case .fluidOunce: .fluidOunce
        case .cup: .cup
        case .gram, .serving: .gram
        }
    }

    private static func text(_ value: Double, decimals: Bool = true) -> String {
        decimals ? ((value * 10).rounded() / 10).fieldText : String(Int(value.rounded()))
    }
}
