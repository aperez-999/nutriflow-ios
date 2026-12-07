import SwiftUI

/// Log a meal, the way food apps that people stick with do it: find the food first (search,
/// scan, a photo, describe it, or one of your usual foods), then set how much, and see what it adds.
/// Typing numbers is there for anything else ("Quick add"), never in the way.
struct LogMealSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// The foods logged most often, newest version of each.
    let usualFoods: [Meal]
    /// The last foods logged, newest first.
    let recentFoods: [Meal]
    /// What is left of today's calories and protein, for "fits your day".
    let left: Nutrition
    let search: (String) async throws -> SearchResults<FoodResult>
    let estimate: (String) async throws -> MealEstimate
    let estimatePhoto: (Data, String) async throws -> MealEstimate
    /// Closes this sheet and opens the barcode scanner.
    let onScan: () -> Void
    let onSave: (NewMeal) async throws -> Void

    /// Where the food being logged came from; nil while still looking for one.
    private enum Source: Equatable {
        case food(FoodResult)
        case usual
        case described
        case typed
    }

    @State private var source: Source?
    @State private var query = ""
    @State private var foodName = ""
    @State private var mealType: Meal.Kind
    @State private var calories = ""
    @State private var protein = ""
    @State private var carbs = ""
    @State private var fats = ""
    /// From the food's data; there is no field for it, and Quick add leaves it out.
    @State private var extras = Nutrition.zero
    @State private var day = Date.now
    @State private var portion = Portion(unit: .gram, quantity: 100)
    @State private var editingNumbers = false
    /// The estimate sheet, in words or from a photo.
    @State private var estimating: DescribeMealSheet.Mode?
    @State private var history = History.recent

    /// Like a food diary: the foods logged lately, or the ones logged most.
    private enum History: String, CaseIterable, Hashable { case recent = "Recent", frequent = "Frequent" }
    @State private var isSaving = false
    @State private var errorMessage: String?

    /// Starts on `initialKind` (from a meal's "+"), or the meal that fits the time of day.
    init(initialKind: Meal.Kind? = nil, initialDay: DayKey? = nil, usualFoods: [Meal], recentFoods: [Meal] = [], left: Nutrition,
         search: @escaping (String) async throws -> SearchResults<FoodResult>,
         estimate: @escaping (String) async throws -> MealEstimate,
         estimatePhoto: @escaping (Data, String) async throws -> MealEstimate,
         startsWithPhoto: Bool = false,
         onScan: @escaping () -> Void, onSave: @escaping (NewMeal) async throws -> Void) {
        self.usualFoods = usualFoods
        self.recentFoods = recentFoods
        self.left = left
        self.search = search
        self.estimate = estimate
        self.estimatePhoto = estimatePhoto
        _estimating = State(initialValue: startsWithPhoto ? .photo : nil)
        self.onScan = onScan
        self.onSave = onSave
        _mealType = State(initialValue: initialKind ?? .forHour(Calendar.current.component(.hour, from: .now)))
        _day = State(initialValue: initialDay?.storedDate() ?? .now)
    }

    private var canSave: Bool {
        source != nil && !foodName.trimmingCharacters(in: .whitespaces).isEmpty && calories.number != nil && !isSaving
    }

    private var typedNutrition: Nutrition {
        Nutrition(calories: calories.number ?? 0, protein: protein.number ?? 0, carbs: carbs.number ?? 0, fats: fats.number ?? 0)
    }

    var body: some View {
        SheetScaffold(title: "Log a meal", detail: "Find it, set how much, done.") {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $mealType, title: \.rawValue)
                        .accessibilityIdentifier("mealKind")
                    DayChip(day: $day, allowsFuture: true)
                    Spacer(minLength: 0)
                }

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                if let source {
                    chosen(source)
                        .transition(.nfArrive)
                } else {
                    finding
                        .transition(.nfArrive)
                }
            }
            .animation(.nfBase, value: source)
            .animation(.nfBase, value: editingNumbers)
            .errorFeedback(errorMessage)
            .sheet(item: $estimating) { mode in
                DescribeMealSheet(mode: mode, estimate: estimate, estimatePhoto: estimatePhoto) { name, nutrition in
                    choose(.described, name: name, nutrition: nutrition)
                }
            }
        } action: {
            Button(action: save) {
                if isSaving {
                    ProgressView().tint(.onInk)
                } else if case .food = source, !editingNumbers {
                    Text("Log \(portion.description)")
                } else {
                    Text("Log meal")
                }
            }
            .buttonStyle(InkButtonStyle())
            .accessibilityIdentifier("saveMeal")
            .disabled(!canSave)
        }
    }

    // MARK: Finding the food

    private var finding: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Above the search, so results appearing under the field never move them.
            HStack(spacing: 8) {
                EntryChip(title: "Scan", systemImage: "barcode.viewfinder", action: onScan)
                EntryChip(title: "Photo", systemImage: "camera") { estimating = .photo }
                    .accessibilityIdentifier("mealPhoto")
                EntryChip(title: "Describe", systemImage: "text.bubble") { estimating = .words }
                    .accessibilityIdentifier("describeMeal")
                EntryChip(title: "Quick add", systemImage: "number") {
                    choose(.typed, name: query.trimmingCharacters(in: .whitespaces), nutrition: nil)
                }
                .accessibilityIdentifier("quickAdd")
            }

            SearchPicker(
                label: "Food",
                prompt: "Search foods, e.g. greek yogurt",
                text: $query,
                search: search,
                name: \.displayName
            ) { food in
                FoodResultRow(food: food)
            } onPick: { food in
                portion = food.portions.defaultPortion()
                choose(.food(food), name: food.displayName, nutrition: food.portions.nutrition(for: portion))
            }

            if !usualFoods.isEmpty || !recentFoods.isEmpty {
                ChoiceBar(label: "History", options: History.allCases, selection: $history, title: \.rawValue)
                    .accessibilityIdentifier("foodHistory")
                UsualFoodsList(foods: history == .recent && !recentFoods.isEmpty ? recentFoods : usualFoods, onPick: { meal in
                    choose(.usual, name: meal.foodName,
                           nutrition: Nutrition(calories: meal.calories, protein: meal.protein, carbs: meal.carbs,
                                                fats: meal.fats, fiber: meal.fiber ?? 0, sugar: meal.sugar ?? 0, sodium: meal.sodium ?? 0))
                }, onLogAgain: logAgain)
            }
        }
    }

    // MARK: The chosen food

    private func chosen(_ source: Source) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ChosenHeader(name: source == .typed ? nil : foodName, detail: detail(for: source)) { startOver() }

            if source == .typed {
                FormField(label: "Name") {
                    TextField("Name", text: $foodName, prompt: .placeholder("What you ate"))
                        .accessibilityIdentifier("mealName")
                }
            }

            if case .food(let food) = source {
                PortionPicker(portions: food.portions, portion: $portion,
                              left: DayKey(day) == DayKey(.now) ? left : nil)
                    .onChange(of: portion) { fill(with: food.portions.nutrition(for: portion)) }
            }

            if editingNumbers {
                MacroFields(calories: $calories, protein: $protein, carbs: $carbs, fats: $fats)
            } else {
                VStack(alignment: .trailing, spacing: 8) {
                    MacroStrip(nutrition: typedNutrition)
                    Button("Edit numbers") { editingNumbers = true }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                        .accessibilityIdentifier("editNumbers")
                }
            }

            if source == .described {
                Text("Estimated from your description. Change any number that looks off before logging.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
    }

    private func detail(for source: Source) -> String? {
        switch source {
        case .food(let food): food.brandOwner?.titleCasedIfShouting ?? "USDA"
        case .usual: "One of your usual foods"
        case .described: "Estimate"
        case .typed: nil
        }
    }

    // MARK: Actions

    private func choose(_ source: Source, name: String, nutrition: Nutrition?) {
        foodName = name
        if let nutrition { fill(with: nutrition) } else { fill(with: .zero, blank: true) }
        editingNumbers = source == .typed
        self.source = source
    }

    private func startOver() {
        source = nil
        foodName = ""
        editingNumbers = false
        fill(with: .zero, blank: true)
    }

    private func fill(with nutrition: Nutrition, blank: Bool = false) {
        calories = blank ? "" : nutrition.calories.rounded().fieldText
        protein = blank ? "" : nutrition.protein.fieldText
        carbs = blank ? "" : nutrition.carbs.fieldText
        fats = blank ? "" : nutrition.fats.fieldText
        extras = blank ? .zero : nutrition
    }

    /// "+" on a usual food logs it again straight away, as this meal, on the chosen day.
    private func logAgain(_ meal: Meal) {
        submit(NewMeal(again: meal, as: mealType, on: DayKey(day)))
    }

    private func save() {
        guard canSave, let kcal = calories.number else { return }
        var meal = NewMeal(
            date: DayKey(day).storedDate(),
            mealType: mealType,
            foodName: foodName.trimmingCharacters(in: .whitespaces),
            calories: kcal,
            protein: protein.number ?? 0,
            carbs: carbs.number ?? 0,
            fats: fats.number ?? 0
        )
        // Fiber, sugar and sodium come from the food's data, unless the numbers were typed.
        if source != .typed { meal.setExtras(from: extras) }
        submit(meal)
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

/// A small way in: scan, a photo, describe or type.
private struct EntryChip: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .nfFont(.label)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(.surface, in: .capsule)
        }
        .buttonStyle(PressableStyle())
    }
}

/// The food being logged, with a way back to the search.
private struct ChosenHeader: View {
    let name: String?
    let detail: String?
    let onStartOver: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name ?? "Quick add")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .accessibilityIdentifier("chosenFood")
                if let detail {
                    Text(detail)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
            }
            Spacer(minLength: 8)
            Button(action: onStartOver) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.ink)
                    .frame(width: 32, height: 32)
                    .background(.surfaceMuted, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose another food")
            .accessibilityIdentifier("startOver")
        }
    }
}

/// Calories and macros as four small fields in one row (two rows at large text sizes).
private struct MacroFields: View {
    @Binding var calories: String
    @Binding var protein: String
    @Binding var carbs: String
    @Binding var fats: String

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: dynamicTypeSize >= .xLarge ? 2 : 4)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
            CompactNumberField(label: "kcal", text: $calories, allowsDecimals: false, identifier: "calories")
            CompactNumberField(label: "Protein g", text: $protein, identifier: "protein")
            CompactNumberField(label: "Carbs g", text: $carbs, identifier: "carbs")
            CompactNumberField(label: "Fat g", text: $fats, identifier: "fats")
        }
    }
}

private struct CompactNumberField: View {
    let label: String
    @Binding var text: String
    var allowsDecimals = true
    let identifier: String

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .lineLimit(1)
            TextField(label, text: $text, prompt: .placeholder("0"))
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .monospacedDigit()
                .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
                .focused($isFocused)
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(.surface, in: .rect(cornerRadius: Radius.control))
                .overlay(RoundedRectangle(cornerRadius: Radius.control).strokeBorder(isFocused ? Color.borderStrong : Color.border))
                .accessibilityIdentifier(identifier)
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
            VStack(spacing: 0) {
                ForEach(foods) { meal in
                    HStack(spacing: 12) {
                        Button { onPick(meal) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meal.foodName)
                                    .nfFont(.label)
                                    .foregroundStyle(.ink)
                                    .lineLimit(2)
                                Text("\(Int(meal.calories.rounded())) kcal, \(meal.protein.fieldText) g protein")
                                    .nfFont(.caption)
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
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                if let brand = food.brandOwner {
                    Text(brand.titleCasedIfShouting)
                        .nfFont(.caption)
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
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                Text("\(nutrition.protein.fieldText) g protein, \(portion.description)")
                    .nfFont(.caption)
                    .foregroundStyle(Flow.fuel.text)
            }
        }
    }
}
