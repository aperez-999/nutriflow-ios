import SwiftUI

/// A logged food, opened the way it was added: its name, the amount picker (in the measure it
/// was picked in, or g, oz, ml, fl oz) with the numbers following, and "Edit numbers" to type
/// them. A food logged without a weight can be given one, and then changes by weight too.
struct EditMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    let meal: Meal
    let onSave: (MealChange) async throws -> Void

    @State private var name: String
    @State private var renaming = false
    @State private var kind: Meal.Kind
    /// What was logged weighed, in grams (or ml): from the log, or given here.
    @State private var baseGrams: Double?
    @State private var portion: Portion
    /// The amount as the sheet opened with it; it stands for "as logged".
    @State private var startPortion: Portion
    @State private var editingNumbers = false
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
        let start = meal.portion?.portion ?? Self.startingPortion(grams: grams, drink: meal.unit == "ml", system: .current)
        _portion = State(initialValue: start)
        _startPortion = State(initialValue: start)
        _calories = State(initialValue: Self.text(meal.calories, decimals: false))
        _protein = State(initialValue: Self.text(meal.protein))
        _carbs = State(initialValue: Self.text(meal.carbs))
        _fats = State(initialValue: Self.text(meal.fats))
    }

    /// "g", or "ml" for a drink or something weighed by volume.
    private var savedUnit: String {
        if let unit = meal.unit { return unit }
        return [.millilitre, .fluidOunce, .cup].contains(loggedWeightUnit) ? "ml" : "g"
    }

    /// The food as logged, measured the ways adding it was: the measure it was picked in, and
    /// by weight when that's known.
    private var portions: FoodPortions {
        let per100 = baseGrams.map { meal.nutrition.scaled(by: 100 / $0) }
        let one = startPortion.quantity > 0 ? meal.nutrition.scaled(by: 1 / startPortion.quantity) : meal.nutrition
        let picked = startPortion.unit
        switch picked.kind {
        case .serving:
            return FoodPortions(unit: savedUnit, per100: per100,
                                serving: .init(label: picked.name, amount: picked.size, nutrition: one))
        case .measure where picked.size != nil && per100 != nil:
            return FoodPortions(unit: savedUnit, per100: per100, serving: nil,
                                measures: [.init(label: picked.name, grams: picked.size!)])
        case .measure:
            return FoodPortions(unit: savedUnit, per100: per100,
                                serving: .init(label: picked.name, amount: picked.size, nutrition: one))
        default:
            // Picked by weight: weight and volume only.
            return FoodPortions(unit: savedUnit, per100: per100, serving: nil)
        }
    }

    /// The numbers for the amount picked; exactly as logged at the starting amount.
    private var shown: Nutrition {
        portion == startPortion ? meal.nutrition : portions.nutrition(for: portion)
    }

    private var typed: Nutrition {
        Nutrition(calories: calories.number ?? 0, protein: protein.number ?? 0, carbs: carbs.number ?? 0, fats: fats.number ?? 0)
    }

    private var change: MealChange? {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, calories.number != nil else { return nil }
        var change = MealChange()
        if trimmed != meal.foodName { change.foodName = trimmed }
        if kind != meal.mealType { change.mealType = kind }
        func number(_ value: Double, _ old: Double) -> Double? { abs(value - old) >= 0.05 ? value : nil }
        let numbers = editingNumbers ? typed : shown
        change.calories = number(numbers.calories.rounded(), meal.calories.rounded()).map { _ in numbers.calories.rounded() }
        change.protein = number((numbers.protein * 10).rounded() / 10, meal.protein)
        change.carbs = number((numbers.carbs * 10).rounded() / 10, meal.carbs)
        change.fats = number((numbers.fats * 10).rounded() / 10, meal.fats)
        if portion != startPortion {
            // The extras aren't shown here; a new amount carries them along.
            change.fiber = meal.fiber.map { _ in (shown.fiber * 10).rounded() / 10 }
            change.sugar = meal.sugar.map { _ in (shown.sugar * 10).rounded() / 10 }
            change.sodium = meal.sodium.map { _ in shown.sodium.rounded() }
            change.portion = LoggedPortion(portion)
        }
        // The weight, when it changed or was given here.
        if let size = portion.unit.size, baseGrams != nil, portion != startPortion || meal.grams == nil {
            change.grams = (portion.quantity * size * 10).rounded() / 10
            change.unit = savedUnit
            change.portion = LoggedPortion(portion)
        }
        return change
    }

    var body: some View {
        SheetScaffold(title: "Edit food") {
            VStack(alignment: .leading, spacing: 24) {
                HStack(spacing: 8) {
                    MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $kind, title: \.rawValue)
                        .accessibilityIdentifier("editFoodMeal")
                    Spacer(minLength: 0)
                }
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                VStack(alignment: .leading, spacing: 18) {
                    header
                    VStack(alignment: .leading, spacing: 8) {
                        PortionPicker(portions: portions, portion: $portion)
                            .onChange(of: portion) { fill() }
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
                    if editingNumbers {
                        MacroFields(calories: $calories, protein: $protein, carbs: $carbs, fats: $fats)
                            .transition(.nfArrive)
                    } else {
                        VStack(alignment: .trailing, spacing: 8) {
                            MacroStrip(nutrition: shown)
                                .accessibilityIdentifier("editFoodNumbers")
                            Button("Edit numbers") {
                                fill()
                                editingNumbers = true
                            }
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .underline()
                            .accessibilityIdentifier("editNumbers")
                        }
                    }
                }
            }
            .animation(.nfBase, value: editingNumbers)
            .animation(.nfBase, value: renaming)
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

    /// The food's name, large, as on the add-food page; a tap on the pencil renames it.
    @ViewBuilder
    private var header: some View {
        if renaming {
            FormField(label: "Name") {
                TextField("Name", text: $name)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .onSubmit { renaming = false }
                    .accessibilityIdentifier("editFoodName")
            }
            .transition(.nfArrive)
        } else {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .lineLimit(2)
                        .accessibilityIdentifier("chosenFood")
                    Text("Logged at \(meal.mealType.rawValue.lowercased())")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                Spacer(minLength: 8)
                Button { renaming = true } label: {
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.ink)
                        .frame(width: 32, height: 32)
                        .background(.surfaceMuted, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Rename")
                .accessibilityIdentifier("renameFood")
            }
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
            // The weight as typed, in the unit it was typed in, stands for what was logged.
            portion = Portion(unit: Self.portionUnit(for: loggedWeightUnit), quantity: typed)
            startPortion = portion
        }
    }

    /// The typed numbers follow the amount.
    private func fill() {
        calories = Self.text(shown.calories, decimals: false)
        protein = Self.text(shown.protein)
        carbs = Self.text(shown.carbs)
        fats = Self.text(shown.fats)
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

    /// For a food picked before amounts were kept: its weight in the user's first unit,
    /// rounded to read well, or one serving of what was logged when its weight isn't known.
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
