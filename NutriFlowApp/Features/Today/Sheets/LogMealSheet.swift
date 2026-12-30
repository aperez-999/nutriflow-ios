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
    /// How the chosen food was weighed, when that's not the state its entry is for.
    @State private var weighed: CookingYield.State?
    /// Opened onto this saved meal (a batch, from Today's +).
    private let initialSaved: SavedMeal?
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
         startsWithPhoto: Bool = false, initialSaved: SavedMeal? = nil,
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
        self.initialSaved = initialSaved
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
                    AdaptiveRow(spacing: 8) {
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
            .onAppear {
                if let initialSaved, source == nil { pickSaved(initialSaved) }
            }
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
            // Nothing picked yet: no button, the page is for finding the food.
            if source == nil && (isSearching || logged.isEmpty) {
                EmptyView()
            } else if source == nil {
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
                    Text(isConverted ? "Log \(portion.description) cooked" : "Log \(portion.description)")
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
        VStack(alignment: .leading, spacing: 20) {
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
                label: "Search foods",
                showsLabel: false,
                prompt: "Search foods",
                text: $query,
                search: search,
                name: \.displayName,
                accessory: {
                    if purpose == .log {
                        Button(action: onScan) {
                            Image(systemName: "barcode.viewfinder")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(.ink)
                                .frame(width: 44, height: 44)
                                .contentShape(.rect)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Scan a barcode")
                        .accessibilityIdentifier("scanBarcode")
                    }
                },
                top: { yourMatches }
            ) { food in
                FoodResultRow(food: food)
            } onPick: { food in
                portion = food.portions.defaultPortion()
                choose(.food(food), name: food.displayName, nutrition: food.portions.nutrition(for: portion))
            }

            if !isSearching {
                ways.transition(.opacity)
            }

            if !isSearching && (!usualFoods.isEmpty || !recentFoods.isEmpty || purpose == .log) {
                VStack(alignment: .leading, spacing: 12) {
                    HistoryTabs(options: historyOptions, selection: Binding(get: { history }, set: { storedHistory = $0 }))
                        // Four words on one line.
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                        .accessibilityIdentifier("foodHistory")
                    Group {
                        if history == .saved {
                            SavedMealsList(meals: savedMeals, onPick: pickSaved,
                                           onLog: { $0.cookedGrams == nil ? submit(NewMeal(saved: $0, as: mealType, on: DayKey(day))) : pickSaved($0) },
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

    /// The other ways in, under the search: a photo, say it (or describe), or type the numbers.
    /// The scanner sits in the search field.
    private var ways: some View {
        AdaptiveRow(spacing: 8) {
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

            if case .saved(let meal) = source, let cooked = meal.cookedGrams {
                Text("The whole batch is \(Int(cooked.rounded()).formatted()) g cooked. Weigh your share.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("batchNote")
            }

            if let portions = pickerPortions {
                PortionPicker(portions: portions, portion: $portion,
                              // Its "fits your day" amount is in the entry's state, so not while converting.
                              left: DayKey(day) == DayKey(.now) && !isConverted ? left : nil)
                    .onChange(of: portion) { fill(with: portions.nutrition(for: loggedPortion)) }
                    .onChange(of: weighed) { fill(with: portions.nutrition(for: loggedPortion)) }
                if let fit = cookFit {
                    weighing(fit)
                }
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
                VStack(alignment: .leading, spacing: 8) {
                    MacroStrip(nutrition: typedNutrition)
                    HStack(alignment: .firstTextBaseline) {
                        // What today has left after this, for today only.
                        if DayKey(day) == DayKey(.now), purpose == .log, left.calories > 0 {
                            let after = Int((left.calories - typedNutrition.calories).rounded())
                            Text(after >= 0 ? "Leaves \(after.formatted()) kcal today" : "\((-after).formatted()) kcal over today")
                                .nfFont(.caption)
                                .foregroundStyle(after >= 0 ? Color.inkMuted : Flow.fuel.text)
                                .contentTransition(.numericText(value: Double(after)))
                                .accessibilityIdentifier("leavesToday")
                        }
                        Spacer(minLength: 8)
                        Button("Edit numbers") { editingNumbers = true }
                            .nfFont(.label)
                            .foregroundStyle(.tint)
                            .accessibilityIdentifier("editNumbers")
                    }
                }
            }

            if source == .described {
                Text("An estimate. Fix anything that looks off.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
    }

    /// Raw or cooked, when the entry says which and weighing the other one would change the
    /// numbers. A note says what's logged, and that it's close rather than exact.
    private func weighing(_ fit: CookingYield.Fit) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ChoiceBar(label: "You weighed it", options: CookingYield.State.allCases,
                      selection: Binding(get: { weighed ?? fit.entry }, set: { weighed = $0 == fit.entry ? nil : $0 }),
                      title: \.rawValue, flow: .fuel)
                .accessibilityIdentifier("weighedState")
            Text(isConverted
                 ? "\(portion.description) \(weighed?.rawValue.lowercased() ?? "") is about \(loggedPortion.description) \(fit.entry.rawValue.lowercased()), and that’s what gets logged. Cooked weights vary, so it’s close, not exact."
                 : "These numbers are for it \(fit.entry.rawValue.lowercased()). If you weighed it \(fit.entry == .raw ? "cooked" : "raw"), pick \(fit.entry == .raw ? "Cooked" : "Raw").")
                .nfFont(.caption)
                .foregroundStyle(isConverted ? Color.ink : .inkMuted)
                .fixedSize(horizontal: false, vertical: true)
                .contentTransition(.opacity)
                .accessibilityIdentifier("weighedNote")
        }
        .animation(.nfBase, value: isConverted)
    }

    /// The chosen food's raw or cooked state, when the conversion applies to how it's measured.
    private var cookFit: CookingYield.Fit? {
        guard portion.unit.kind == .gram || portion.unit.kind == .ounce else { return nil }
        switch source {
        case .food(let food): return CookingYield.fit(for: food.description, packaged: food.dataType?.lowercased().contains("branded") == true)
        case .usual(let meal): return CookingYield.fit(for: meal.foodName)
        default: return nil
        }
    }

    private var isConverted: Bool { cookFit != nil && weighed != nil }

    /// What the entry counts: the amount weighed, turned into the entry's state if it was
    /// weighed in the other.
    private var loggedPortion: Portion {
        guard let fit = cookFit, let weighed, let size = portion.unit.size else { return portion }
        let grams = CookingYield.entryGrams(portion.quantity * size, weighed: weighed, fit: fit)
        return Portion(unit: portion.unit, quantity: ((grams / size) * 10).rounded() / 10)
    }

    private func detail(for source: Source) -> String? {
        switch source {
        case .food(let food): food.brandOwner?.titleCasedIfShouting ?? "USDA"
        case .usual: "Yours"
        case .described: "Estimate"
        case .typed: nil
        case .saved(let meal): meal.cookedGrams == nil ? "Saved meal, \(meal.items.count) \(meal.items.count == 1 ? "food" : "foods")"
                                                       : "Batch, \(meal.items.count) \(meal.items.count == 1 ? "food" : "foods")"
        }
    }

    // MARK: Actions

    /// How the chosen food is measured: a found food's portions, or a usual food's as it was
    /// logged (when it was logged with an amount).
    private var pickerPortions: FoodPortions? {
        switch source {
        case .food(let food): food.portions
        case .usual(let meal): meal.loggedPortions
        case .saved(let meal): meal.batchPortions
        default: nil
        }
    }

    /// A saved meal to log. A batch is never logged whole in one tap: it opens to weigh a share,
    /// a quarter of the pot to start.
    private func pickSaved(_ meal: SavedMeal) {
        if let portions = meal.batchPortions, let cooked = meal.cookedGrams {
            portion = Portion(unit: .gram, quantity: max(10, (cooked / 4 / 10).rounded() * 10))
            choose(.saved(meal), name: meal.name, nutrition: portions.nutrition(for: portion))
        } else {
            choose(.saved(meal), name: meal.name, nutrition: meal.total)
        }
    }

    private func choose(_ source: Source, name: String, nutrition: Nutrition?) {
        describedGrams = nil
        foodName = name
        if let nutrition { fill(with: nutrition) } else { fill(with: .zero, blank: true) }
        editingNumbers = source == .typed
        weighed = nil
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
        if case .saved(let saved) = source, !editingNumbers, saved.cookedGrams == nil {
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
        if let portions = pickerPortions { meal.setAmount(loggedPortion, of: portions) }
        if isConverted, let weighed {
            meal.notes = "Weighed \(portion.description) \(weighed.rawValue.lowercased())"
        }
        if case .saved(let saved) = source, saved.cookedGrams != nil {
            meal.notes = "From the batch: " + saved.items.map(\.name).joined(separator: ", ")
        }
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

/// A way in: a photo, say it, describe or type. An icon beside a word, three to a row.
private struct WayTile: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .medium))
                Text(title)
                    .nfFont(.label)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(.themeSurface, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect)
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
                .background(.themeSurface, in: .rect(cornerRadius: Radius.control))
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
        .sensoryFeedback(.selection, trigger: selection)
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
                         detail: "\(meal.amountText), \(Int(meal.calories.rounded())) kcal, \(Int(meal.protein.rounded())) g protein",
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
                Text("\(Int(nutrition.protein.rounded())) g protein, \(portion.description)")
                    .nfFont(.caption)
                    .foregroundStyle(Flow.fuel.text)
            }
        }
    }
}
