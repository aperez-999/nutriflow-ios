import SwiftUI

/// Log a meal, the way food apps that people stick with do it: find the food first (search,
/// scan, a photo, describe it, or one of your usual foods), then set how much, and see what it adds.
/// Typing numbers is there for anything else ("Quick add"), never in the way.
struct LogMealSheet: View {
    /// Logging to the diary, or picking one food for a saved meal (nothing is logged then).
    enum Purpose { case log, addFood }

    @Environment(\.dismiss) private var dismiss
    var purpose = Purpose.log
    /// The account's saved meals, under History's Saved.
    var savedMeals: [SavedMeal] = []
    /// The foods logged most often, newest version of each.
    let usualFoods: [Meal]
    /// The last foods logged, newest first.
    let recentFoods: [Meal]
    /// Every different food logged, most often first, for search.
    var allFoods: [Meal] = []
    /// A search result was logged (its USDA id), so the foods people pick come first.
    var onPicked: (String) -> Void = { _ in }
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
        /// A food logged before, with the amount it was logged at.
        case usual(Meal)
        case described
        case typed
        case saved(SavedMeal)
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
    /// The weight of a described or photographed meal, so its amount can be changed later.
    @State private var describedGrams: Double?
    /// Quick add's optional amount and its unit.
    @State private var typedAmount = ""
    @State private var typedUnit = FoodAmountUnit.starting(drink: false)
    @State private var day = Date.now
    @State private var portion = Portion(unit: .gram, quantity: 100)
    @State private var editingNumbers = false
    /// The estimate sheet, in words or from a photo.
    @State private var estimating: DescribeMealSheet.Mode?
    /// The tab last looked at, so a routine opens where it left off.
    @AppStorage("foodHistoryTab") private var storedHistory = History.recent
    @AppStorage(FavoriteFoods.storageKey) private var favorites = ""
    @State private var creatingSavedMeal = false
    @State private var saying = false

    /// Like a food diary: the foods logged lately, the ones logged most, starred ones, or saved meals.
    private enum History: String, CaseIterable, Hashable {
        case recent = "Recent", frequent = "Frequent", favorites = "Favorites", saved = "Saved"
    }

    private var historyOptions: [History] { purpose == .log ? History.allCases : [.recent, .frequent, .favorites] }
    private var history: History { historyOptions.contains(storedHistory) ? storedHistory : .recent }

    private func foods(for tab: History) -> [Meal] {
        switch tab {
        case .recent: recentFoods.isEmpty ? usualFoods : recentFoods
        case .frequent: allFoods.isEmpty ? usualFoods : Array(allFoods.prefix(15))
        case .favorites: FavoriteFoods.foods(in: favorites, from: allFoods.isEmpty ? usualFoods : allFoods)
        case .saved: []
        }
    }
    @State private var isSaving = false
    @State private var errorMessage: String?
    /// What's been logged since the sheet opened: it stays open for the next food.
    @State private var logged: [String] = []

    /// Starts on `initialKind` (from a meal's "+"), or the meal that fits the time of day.
    init(purpose: Purpose = .log, savedMeals: [SavedMeal] = [],
         initialKind: Meal.Kind? = nil, initialDay: DayKey? = nil, usualFoods: [Meal], recentFoods: [Meal] = [], allFoods: [Meal] = [],
         left: Nutrition,
         search: @escaping (String) async throws -> SearchResults<FoodResult>,
         estimate: @escaping (String) async throws -> MealEstimate,
         estimatePhoto: @escaping (Data, String) async throws -> MealEstimate,
         startsWithPhoto: Bool = false,
         onScan: @escaping () -> Void, onSave: @escaping (NewMeal) async throws -> Void,
         onPicked: @escaping (String) -> Void = { _ in }) {
        self.purpose = purpose
        self.savedMeals = savedMeals
        self.usualFoods = usualFoods
        self.recentFoods = recentFoods
        self.allFoods = allFoods
        self.onPicked = onPicked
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
        SheetScaffold(title: purpose == .log ? "Log a meal" : "Add a food",
                      detail: nil) {
            VStack(alignment: .leading, spacing: 24) {
                if purpose == .log {
                    HStack(spacing: 8) {
                        MenuChip(label: "Meal", options: Meal.Kind.allCases, selection: $mealType, title: \.rawValue)
                            .accessibilityIdentifier("mealKind")
                        DayChip(day: $day, allowsFuture: true)
                        Spacer(minLength: 0)
                    }
                }

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                if source == nil && !logged.isEmpty {
                    loggedSoFar
                        .transition(.nfArrive)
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
            .sheet(isPresented: $creatingSavedMeal) {
                SavedMealSheet(meal: nil)
            }
            .sheet(isPresented: $saying) {
                SayMealSheet(kind: mealType, day: DayKey(day), yours: allFoods.isEmpty ? usualFoods : allFoods,
                             estimate: estimate) { meal in
                    try await onSave(meal)
                    withAnimation(.nfExpand) { logged.append(meal.foodName) }
                }
            }
            .sheet(item: $estimating) { mode in
                DescribeMealSheet(mode: mode, estimate: estimate, estimatePhoto: estimatePhoto) { name, nutrition, grams in
                    choose(.described, name: name, nutrition: nutrition)
                    describedGrams = grams
                }
            }
        } action: {
            // While a search is typed there is nothing to log yet, and a button over the
            // keyboard would only cover the results.
            if source == nil && isSearching {
                EmptyView()
            } else if source == nil && !logged.isEmpty {
                Button("Done") { dismiss() }
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("doneLogging")
            } else {
            Button(action: save) {
                if isSaving {
                    ProgressView().tint(.onInk)
                } else if purpose == .addFood {
                    Text("Add to meal")
                } else if pickerPortions != nil, !editingNumbers {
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
    }

    // MARK: Finding the food

    /// While a search is typed, the other ways in step aside so the results have the room.
    private var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// "Logged: Banana, Chicken breast", above the search for the next one.
    private var loggedSoFar: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Flow.fuel.text)
            Text("Logged: \(logged.joined(separator: ", "))")
                .nfFont(.label)
                .foregroundStyle(.ink)
                .lineLimit(2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("loggedSoFar")
    }

    private var finding: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !isSearching {
                ways.transition(.opacity.combined(with: .move(edge: .top)))
            }

            if isSearching {
                // Not in the results? Type the numbers in, under the name already typed. Above the
                // field, so the results under it never hide it.
                Button {
                    choose(.typed, name: query.trimmingCharacters(in: .whitespaces), nutrition: nil)
                } label: {
                    Label("Quick add “\(query.trimmingCharacters(in: .whitespaces))”", systemImage: "number")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quickAdd")
                .transition(.opacity)
            }

            SearchPicker(
                label: "Food",
                prompt: "Search foods",
                text: $query,
                search: search,
                name: \.displayName,
                top: { yourMatches }
            ) { food in
                FoodResultRow(food: food)
            } onPick: { food in
                portion = food.portions.defaultPortion()
                choose(.food(food), name: food.displayName, nutrition: food.portions.nutrition(for: portion))
            }

            if !isSearching && (!usualFoods.isEmpty || !recentFoods.isEmpty || purpose == .log) {
                VStack(alignment: .leading, spacing: 12) {
                    HistoryTabs(options: historyOptions, selection: Binding(get: { history }, set: { storedHistory = $0 }))
                        .accessibilityIdentifier("foodHistory")
                    Group {
                        if history == .saved {
                            SavedMealsList(meals: savedMeals, onPick: { choose(.saved($0), name: $0.name, nutrition: $0.total) },
                                           onLog: { submit(NewMeal(saved: $0, as: mealType, on: DayKey(day))) },
                                           onNew: { creatingSavedMeal = true })
                        } else {
                            let foods = foods(for: history)
                            if foods.isEmpty {
                                Text(history == .favorites ? "Hold a food and tap Favorite to keep it here."
                                                           : "Foods you log show up here.")
                                    .nfFont(.body)
                                    .foregroundStyle(.inkMuted)
                                    .padding(.horizontal, 4)
                                    .accessibilityIdentifier("historyEmpty")
                            } else {
                                UsualFoodsList(foods: foods, favorites: $favorites, onPick: { meal in
                                    portion = meal.startingPortion
                                    choose(.usual(meal), name: meal.foodName, nutrition: meal.nutrition)
                                }, onLogAgain: logAgain, actionLabel: purpose == .log ? "Log" : "Add")
                            }
                        }
                    }
                    .id(history)
                    .transition(.nfArrive)
                }
                .animation(.nfBase, value: history)
                .transition(.opacity)
            }
        }
        .animation(.nfExpand, value: isSearching)
    }

    /// Foods of yours that match the search, above the database's: logged again at the
    /// amount you had them, with the numbers you logged.
    @ViewBuilder private var yourMatches: some View {
        let matches = UsualFoods.matching(query, in: allFoods)
        if isSearching && !matches.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Yours")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .padding(.horizontal, 4)
                UsualFoodsList(foods: matches, favorites: $favorites, onPick: { meal in
                    portion = meal.startingPortion
                    choose(.usual(meal), name: meal.foodName, nutrition: meal.nutrition)
                }, onLogAgain: logAgain, actionLabel: purpose == .log ? "Log" : "Add")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("yourMatches")
            .transition(.opacity)
        }
    }

    /// Scan, a photo, describe or quick add: four small ways in, in one row.
    private var ways: some View {
        HStack(spacing: 8) {
            if purpose == .log {
                WayTile(title: "Scan", systemImage: "barcode.viewfinder", action: onScan)
                    .accessibilityIdentifier("scanBarcode")
            }
            WayTile(title: "Photo", systemImage: "camera") { estimating = .photo }
                .accessibilityIdentifier("mealPhoto")
            // Logging: one sentence, every food in it logged on its own. Adding one food to a
            // saved meal: a description that makes one food.
            if purpose == .log {
                WayTile(title: "Say it", systemImage: "mic") { saying = true }
                    .accessibilityIdentifier("sayMeal")
            } else {
                WayTile(title: "Describe", systemImage: "text.bubble") { estimating = .words }
                    .accessibilityIdentifier("describeMeal")
            }
            WayTile(title: "Quick add", systemImage: "number") {
                choose(.typed, name: query.trimmingCharacters(in: .whitespaces), nutrition: nil)
            }
            .accessibilityIdentifier("quickAdd")
        }
    }

    // MARK: The chosen food

    private func chosen(_ source: Source) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            ChosenHeader(name: source == .typed ? nil : foodName, detail: detail(for: source)) { startOver() }

            if case .saved(let meal) = source {
                VStack(spacing: 0) {
                    ForEach(meal.items) { item in
                        if item != meal.items.first { RowDivider() }
                        HStack {
                            Text(item.name).nfFont(.label).foregroundStyle(.ink).lineLimit(2)
                            Spacer(minLength: 8)
                            Text("\(Int(item.calories.rounded())) kcal")
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                                .monospacedDigit()
                        }
                        .padding(.vertical, 12)
                    }
                }
                .rowGroup()
            }

            if source == .typed {
                FormField(label: "Name") {
                    TextField("Name", text: $foodName, prompt: .placeholder("What you ate"))
                        .accessibilityIdentifier("mealName")
                }
            }

            if let portions = pickerPortions {
                PortionPicker(portions: portions, portion: $portion,
                              left: DayKey(day) == DayKey(.now) ? left : nil)
                    .onChange(of: portion) { fill(with: portions.nutrition(for: portion)) }
            }

            if editingNumbers {
                MacroFields(calories: $calories, protein: $protein, carbs: $carbs, fats: $fats)
                if source == .typed {
                    // Optional: with a weight, the amount can be changed later and the numbers follow.
                    HStack(spacing: 8) {
                        NumberField(label: "Amount (optional)", unit: typedUnit.rawValue, text: $typedAmount, identifier: "quickAddAmount")
                        Menu {
                            Picker("Unit", selection: $typedUnit) {
                                ForEach(FoodAmountUnit.measured) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.ink)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Unit, \(typedUnit.rawValue)")
                    }
                }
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
                Text("An estimate. Fix anything that looks off.")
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
        case .saved(let meal): "Saved meal, \(meal.items.count) \(meal.items.count == 1 ? "food" : "foods")"
        }
    }

    // MARK: Actions

    /// How the chosen food is measured: a found food's portions, or a usual food's as it was
    /// logged (when it was logged with an amount).
    private var pickerPortions: FoodPortions? {
        switch source {
        case .food(let food): food.portions
        case .usual(let meal): meal.loggedPortions
        default: nil
        }
    }

    private func choose(_ source: Source, name: String, nutrition: Nutrition?) {
        describedGrams = nil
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
        if case .saved(let saved) = source, !editingNumbers {
            submit(NewMeal(saved: saved, as: mealType, on: DayKey(day)))
            return
        }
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
        if let portions = pickerPortions { meal.setAmount(portion, of: portions) }
        if source == .typed, let amount = typedAmount.number, amount > 0, let size = typedUnit.size {
            meal.grams = (amount * size * 10).rounded() / 10
            meal.unit = typedUnit == .millilitre || typedUnit == .fluidOunce || typedUnit == .cup ? "ml" : "g"
        }
        if source == .described, let describedGrams, describedGrams > 0 {
            meal.grams = (describedGrams * 10).rounded() / 10
            meal.unit = "g"
        }
        submit(meal)
    }

    private func submit(_ meal: NewMeal) {
        guard !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(meal)
                if case .food(let food) = source, Int(food.id) != nil { onPicked(food.id) }
                guard purpose == .log else { dismiss(); return }
                // Logged: back to finding the next food, the meal and day kept.
                withAnimation(.nfExpand) {
                    logged.append(meal.foodName)
                    query = ""
                    startOver()
                }
                isSaving = false
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// A small way in: scan, a photo, describe or type. An icon over a word, so four fit one row.
private struct WayTile: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Flow.fuel.text)
                    .frame(width: 44, height: 44)
                    .background(Flow.fuel.subtle, in: .circle)
                Text(title)
                    .nfFont(.caption)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(.surface, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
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
struct MacroFields: View {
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

struct CompactNumberField: View {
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
/// The history's tabs: plain words, the chosen one in ink with a line under it.
private struct HistoryTabs<Tab: RawRepresentable & Hashable>: View where Tab.RawValue == String {
    let options: [Tab]
    @Binding var selection: Tab
    @Namespace private var underline

    var body: some View {
        HStack(spacing: 20) {
            ForEach(options, id: \.self) { tab in
                let isSelected = tab == selection
                Button {
                    withAnimation(.nfFast) { selection = tab }
                } label: {
                    Text(tab.rawValue)
                        .nfFont(.label)
                        .foregroundStyle(isSelected ? Color.ink : .inkMuted)
                        .padding(.vertical, 8)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Capsule()
                                    .fill(Color.ink)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "underline", in: underline)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .haptic(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
    }
}

/// Your foods: the amount you had and its numbers, a star on favorites. Hold one to star it.
private struct UsualFoodsList: View {
    let foods: [Meal]
    @Binding var favorites: String
    let onPick: (Meal) -> Void
    let onLogAgain: (Meal) -> Void
    var actionLabel = "Log"

    var body: some View {
        VStack(spacing: 0) {
            ForEach(foods) { meal in
                if meal != foods.first { RowDivider() }
                let starred = FavoriteFoods.contains(meal.foodName, in: favorites)
                QuickRow(title: meal.foodName, starred: starred,
                         detail: "\(meal.amountText), \(Int(meal.calories.rounded())) kcal, \(meal.protein.fieldText) g protein",
                         actionLabel: "\(actionLabel) \(meal.foodName) again",
                         onPick: { onPick(meal) }, onAction: { onLogAgain(meal) })
                    .contextMenu {
                        Button(starred ? "Remove from favorites" : "Favorite", systemImage: starred ? "star.slash" : "star") {
                            withAnimation(.nfBase) { favorites = FavoriteFoods.toggling(meal.foodName, in: favorites) }
                        }
                    }
            }
        }
        .rowGroup()
    }
}

/// Saved meals: tap one to see its foods, or + to log it now. The last row makes a new one.
private struct SavedMealsList: View {
    let meals: [SavedMeal]
    let onPick: (SavedMeal) -> Void
    let onLog: (SavedMeal) -> Void
    let onNew: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(meals) { meal in
                QuickRow(title: meal.name, detail: meal.summary, actionLabel: "Log \(meal.name)",
                         onPick: { onPick(meal) }, onAction: { onLog(meal) })
                RowDivider()
            }
            Button(action: onNew) {
                Label(meals.isEmpty ? "Save your first meal" : "New saved meal", systemImage: "plus")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("newSavedMeal")
            if meals.isEmpty {
                Text("Foods you eat together, logged in one tap.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, 14)
            }
        }
        .rowGroup()
    }
}

/// One line of history: a name and its numbers to tap, and a round + to log it straight away.
private struct QuickRow: View {
    let title: String
    var starred = false
    let detail: String
    let actionLabel: String
    let onPick: () -> Void
    let onAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onPick) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(title)
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .lineLimit(2)
                        if starred {
                            Image(systemName: "star.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Flow.fuel.text)
                                .accessibilityLabel("Favorite")
                        }
                    }
                    Text(detail)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Button(action: onAction) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Flow.fuel.text)
                    .frame(width: 34, height: 34)
                    .background(Flow.fuel.subtle, in: .circle)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(actionLabel)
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
