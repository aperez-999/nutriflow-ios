import SwiftUI

/// Fuel: any day's eating against its targets, as a food diary. Today's
/// targets follow the verdict, and Fuel always says what to eat next. Past days can be
/// reviewed and added to; future days planned.
struct FuelView: View {
    @Environment(TodayStore.self) private var store
    let user: User

    @State private var selectedDay: DayKey?
    @State private var foodEntry: FoodEntry?
    @State private var editingTargets = false
    /// "Save as a meal" on a meal in the diary, with its foods.
    @State private var savingMeal: SavedMealDraft?
    @State private var loggingWeight = false
    @State private var editing: Meal?
    /// Select mode: the ids of the ticked foods, or nil when not selecting.
    @State private var selection: Set<String>?
    @AppStorage(FuelNutrient.storageKey) private var nutrients = FuelNutrient.standardValue
    @State private var savedCount = 0
    @State private var errorMessage: String?

    var body: some View {
        let summary = store.summary(goals: user.goals)
        let today = summary.day
        let day = selectedDay ?? today
        // Only today has a verdict; other days measure against the everyday targets.
        let targets = FuelTargets.on(day, today: today, goals: user.goals, level: summary.readiness.level)
        let fuel = FuelDay(meals: store.meals, day: day)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    DayStrip(selected: day, today: today, loggedDays: Set(store.meals.map { DayKey($0.date) })) { picked in
                        withAnimation(.nfBase) { selectedDay = picked }
                    }

                    if case .failed(let message) = store.phase {
                        ErrorNote(message: message)
                        Button("Try again") { Task { await store.load() } }
                            .buttonStyle(InkButtonStyle())
                    } else {
                        if let errorMessage {
                            ErrorNote(message: errorMessage)
                        }
                        Group {
                            DiarySummary(day: day, isToday: day == today, eaten: fuel.eaten, targets: targets,
                                         burned: store.energy?.isReady == true ? store.energy?.expenditure : nil,
                                         nutrients: FuelNutrient.list(nutrients),
                                         lines: advice(fuel: fuel, targets: targets, today: today,
                                                       level: summary.readiness.level, checkIn: summary.checkIn)) {
                                editingTargets = true
                            }
                            meals(fuel, today: today)
                        }
                        .id(day)
                        .transition(.nfArrive)
                        // Weight last, as in a food diary; a tap opens its timeline.
                        WeightCard(energy: store.energy, weighIns: store.weighIns,
                                   plan: WeightPlan(energy: store.energy, goalKg: user.body.goalKg, aboutGoal: user.about.goal,
                                                    currentTarget: user.goals.dailyCalories),
                                   onLogWeight: { loggingWeight = true })
                    }
                }
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .allowsHitTesting(store.phase != .loading)
                .animation(.nfBase, value: store.phase)
                .errorFeedback(errorMessage)
            }
            .background(.canvas)
            .refreshable { await store.load() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Scan a barcode", systemImage: "barcode.viewfinder") { foodEntry = .scanner }
                        .tint(.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if !fuel.meals.isEmpty || selection != nil {
                        Button(selection == nil ? "Select" : "Done") {
                            withAnimation(.nfBase) { selection = selection == nil ? [] : nil }
                        }
                        .tint(.ink)
                        .accessibilityIdentifier("selectFoods")
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if let selection {
                    SelectionBar(count: selection.count,
                                 onMove: { kind in move(chosen(in: fuel), to: kind); self.selection = nil },
                                 onSave: { saveAsMeal(chosen(in: fuel), name: "My meal"); self.selection = nil },
                                 onDelete: { delete(chosen(in: fuel)); self.selection = nil })
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onChange(of: day) { selection = nil }
            .navigationDestination(for: FuelRoute.self) { route in
                switch route {
                case .weight: WeightTimelineView(user: user)
                case .overview(let day): FuelOverviewView(user: user, day: day)
                }
            }
            .sheet(isPresented: $loggingWeight) {
                WeightSheet(current: store.todaysWeight?.kg) { try await store.saveWeight(kg: $0); savedCount += 1 }
            }
            .sheet(isPresented: $editingTargets) {
                TargetsSheet(goals: user.goals) { try await store.updateGoals($0); savedCount += 1 }
            }
            .foodLogging($foodEntry, user: user) { savedCount += 1 }
            .sheet(item: $editing) { meal in
                EditMealSheet(meal: meal) { try await store.update(meal, with: $0); savedCount += 1 }
            }
            .sheet(item: $savingMeal) { draft in
                SavedMealSheet(meal: nil, name: draft.name, items: draft.items)
            }
        }
        .haptic(.success, trigger: savedCount)
        .haptic(.selection, trigger: selectedDay)
    }

    // MARK: Sections

    /// One or two lines under the summary: what to eat next today, or what the day was.
    private func advice(fuel: FuelDay, targets: FuelTargets, today: DayKey, level: Readiness.Level, checkIn: CheckIn?) -> [String] {
        if fuel.day == today {
            return [
                FuelAdvice.next(eaten: fuel.eaten, targets: targets, level: level,
                                hour: Calendar.current.component(.hour, from: .now)),
                FuelTargets.note(goals: user.goals, level: level, checkIn: checkIn),
            ].compactMap { $0 }
        }
        return fuel.day < today
            ? ["Against your everyday targets. Add anything you forgot under its meal."]
            : ["Planning ahead: meals added here count on that day."]
    }

    /// Every meal of the day in one group: a line each with its calories, open for the food.
    private func meals(_ fuel: FuelDay, today: DayKey) -> some View {
        let dayBefore = FuelDay(meals: store.meals, day: fuel.day.adding(days: -1))
        let groups = Array(fuel.byKind.enumerated())
        return SettingsSection(title: "Meals") {
            ForEach(groups, id: \.offset) { index, group in
                let before = dayBefore.byKind.first { $0.kind == group.kind }?.meals ?? []
                if index > 0 { RowDivider() }
                MealGroup(kind: group.kind, meals: group.meals,
                          nutrients: FuelNutrient.list(nutrients),
                          selection: selection == nil ? nil : Binding { selection ?? [] } set: { selection = $0 },
                          logAgainToday: fuel.day != today ? { logAgain($0, on: today) } : nil,
                          sameAsDayBefore: group.meals.isEmpty && !before.isEmpty ? { copy(before, to: fuel.day) } : nil,
                          dayBeforeCalories: before.reduce(0) { $0 + $1.calories },
                          onAdd: { foodEntry = .form(group.kind, on: fuel.day) },
                          onSaveAsMeal: { saveAsMeal(group.meals, name: "My \(group.kind.rawValue.lowercased())") },
                          onEdit: { editing = $0 },
                          onMove: { move($0, to: $1) },
                          onDrop: { ids in move(store.meals.filter { ids.contains($0.id) }, to: group.kind) },
                          onDelete: { delete($0) })
                    .padding(.vertical, 16)
            }
        }
        .animation(.nfBase, value: fuel)
    }

    // MARK: Actions

    private func logAgain(_ meal: Meal, on day: DayKey) {
        errorMessage = nil
        Task {
            do {
                try await store.log(NewMeal(again: meal, as: meal.mealType, on: day))
                savedCount += 1
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    /// A whole meal from the day before, logged again on this day ("same breakfast as yesterday").
    private func copy(_ meals: [Meal], to day: DayKey) {
        errorMessage = nil
        Task {
            do {
                for meal in meals {
                    try await store.log(NewMeal(again: meal, as: meal.mealType, on: day))
                }
                savedCount += 1
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    /// The ticked foods, in diary order.
    private func chosen(in fuel: FuelDay) -> [Meal] {
        fuel.meals.filter { selection?.contains($0.id) == true }
    }

    private func saveAsMeal(_ meals: [Meal], name: String) {
        savingMeal = SavedMealDraft(name: name, items: Array(meals.prefix(SavedMeal.maxItems)).map(SavedMeal.Item.init))
    }

    private func move(_ meals: [Meal], to kind: Meal.Kind) {
        errorMessage = nil
        Task {
            do {
                try await store.move(meals, to: kind)
                savedCount += 1
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    private func delete(_ meals: [Meal]) {
        errorMessage = nil
        Task {
            do {
                try await store.delete(meals)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    private func delete(_ meal: Meal) {
        errorMessage = nil
        Task {
            do {
                try await store.delete(meal)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

// MARK: - Day strip

/// A week at a time: tap a day to see it, or step to the week before or after.
private struct DayStrip: View {
    let selected: DayKey
    let today: DayKey
    /// Days with something logged get a dot.
    let loggedDays: Set<DayKey>
    let onSelect: (DayKey) -> Void

    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday

    /// The selected day's week, from the day weeks start on in Settings.
    private var week: [DayKey] {
        let first = weekStart.start(of: selected)
        return (0..<7).map { first.adding(days: $0) }
    }

    /// Two weeks ahead is as far as planning goes.
    private var maxDay: DayKey { today.adding(days: 14) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Text(label)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .contentTransition(.opacity)
                Spacer()
                if selected != today {
                    Button("Today") { onSelect(today) }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .underline()
                        .accessibilityIdentifier("jumpToToday")
                        .padding(.trailing, 8)
                        .transition(.opacity)
                }
                StepButton(systemImage: "chevron.left", label: "Week before") { onSelect(selected.adding(days: -7)) }
                StepButton(systemImage: "chevron.right", label: "Week after", isEnabled: selected < maxDay) {
                    onSelect(min(selected.adding(days: 7), maxDay))
                }
            }
            HStack(spacing: 6) {
                ForEach(week, id: \.self) { day in
                    dayCell(day)
                }
            }
        }
        .animation(.nfBase, value: selected)
    }

    private var label: String {
        if selected == today { return "Today" }
        if selected == today.adding(days: -1) { return "Yesterday" }
        if selected == today.adding(days: 1) { return "Tomorrow" }
        return selected.startDate().formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }

    private func dayCell(_ day: DayKey) -> some View {
        let date = day.startDate()
        let isSelected = day == selected
        let isToday = day == today
        let isAvailable = day <= maxDay
        return Button { onSelect(day) } label: {
            VStack(spacing: 4) {
                Text(date.formatted(.dateTime.weekday(.narrow)))
                    .nfFont(.caption)
                    .foregroundStyle(isSelected ? Color.onInk : Color.inkMuted)
                Text(date.formatted(.dateTime.day()))
                    .nfFont(.number(20, relativeTo: .headline))
                    .foregroundStyle(isSelected ? Color.onInk : Color.ink)
                Circle()
                    .fill(loggedDays.contains(day) ? (isSelected ? Color.onInk : Flow.fuel.solid) : Color.clear)
                    .frame(width: 5, height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(isSelected ? Color.ink : Color.surface, in: .rect(cornerRadius: Radius.control))
            .overlay(RoundedRectangle(cornerRadius: Radius.control)
                .strokeBorder(isToday && !isSelected ? Color.borderStrong : Color.border, lineWidth: isToday && !isSelected ? 1.5 : 1))
        }
        .buttonStyle(PressableStyle())
        .disabled(!isAvailable)
        .opacity(isAvailable ? 1 : 0.35)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Meals

/// One meal of the day, as a food diary has it: + to add, its name, calories and the nutrients
/// picked on Fuel, and its foods under a header that opens and closes. Foods can be dragged in
/// from another meal.
private struct MealGroup: View {
    let kind: Meal.Kind
    let meals: [Meal]
    let nutrients: [FuelNutrient]
    /// Select mode: tapping a food ticks it instead of opening it.
    let selection: Binding<Set<String>>?
    /// On other days, a food can be logged again today.
    let logAgainToday: ((Meal) -> Void)?
    /// When this meal is empty and the day before had it: log the same again.
    var sameAsDayBefore: (() -> Void)?
    var dayBeforeCalories: Double = 0
    let onAdd: () -> Void
    let onSaveAsMeal: () -> Void
    let onEdit: (Meal) -> Void
    let onMove: ([Meal], Meal.Kind) -> Void
    /// Foods dropped here from another meal, by id.
    let onDrop: ([String]) -> Void
    let onDelete: (Meal) -> Void

    @State private var isOpen: Bool?
    @State private var isTargeted = false

    private var open: Bool { isOpen ?? !meals.isEmpty }
    private var otherKinds: [Meal.Kind] { Meal.Kind.allCases.filter { $0 != kind } }

    private var total: Nutrition {
        meals.map(\.nutrition).reduce(.zero) {
            Nutrition(calories: $0.calories + $1.calories, protein: $0.protein + $1.protein,
                      carbs: $0.carbs + $1.carbs, fats: $0.fats + $1.fats,
                      fiber: $0.fiber + $1.fiber, sugar: $0.sugar + $1.sugar, sodium: $0.sodium + $1.sodium)
        }
    }

    /// "P 32 g · C 40 g · F 12 g", from the nutrients picked on Fuel.
    private var totalsLine: String {
        nutrients.map { "\($0.short) \(Int($0.eaten(total).rounded()))\u{00A0}\($0.unit)" }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Flow.fuel.text)
                        .frame(width: 32, height: 32)
                        .background(Flow.fuel.subtle, in: .circle)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Add to \(kind.rawValue.lowercased())")
                Button { withAnimation(.nfExpand) { isOpen = !open } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.rawValue)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                            if !meals.isEmpty {
                                Text(totalsLine)
                                    .nfFont(.caption)
                                    .foregroundStyle(.inkMuted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                    .accessibilityIdentifier("mealTotals-\(kind.rawValue)")
                            }
                        }
                        Spacer(minLength: 4)
                        if !meals.isEmpty {
                            Text("\(Int(total.calories.rounded()).formatted()) kcal")
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                                .contentTransition(.numericText(value: total.calories))
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(meals.isEmpty)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHint(meals.isEmpty ? "" : open ? "Hides the foods" : "Shows the foods")
                if !meals.isEmpty && selection == nil {
                    Menu {
                        Button("Save as a meal", systemImage: "bookmark", action: onSaveAsMeal)
                        if !otherKinds.isEmpty {
                            Menu("Move all to", systemImage: "arrow.right") {
                                ForEach(otherKinds) { other in
                                    Button(other.rawValue) { onMove(meals, other) }
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundStyle(.inkMuted)
                            .frame(width: 32, height: 44)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("More for \(kind.rawValue.lowercased())")
                    .accessibilityIdentifier("mealMenu-\(kind.rawValue)")
                }
            }
            if let sameAsDayBefore, selection == nil {
                sameButton(sameAsDayBefore).padding(.top, 10)
            }
            if open && !meals.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(meals) { meal in
                        RowDivider()
                        row(meal)
                    }
                }
                .padding(.top, 8)
                .transition(.nfArrive)
            }
        }
        .padding(8)
        .background(isTargeted ? Flow.fuel.subtle : Color.clear, in: .rect(cornerRadius: Radius.control))
        .padding(-8)
        .animation(.nfBase, value: isTargeted)
        .dropDestination(for: String.self) { ids, _ in
            let moving = ids.filter { id in !meals.contains { $0.id == id } }
            guard !moving.isEmpty else { return false }
            onDrop(moving)
            return true
        } isTargeted: { isTargeted = $0 }
    }

    @ViewBuilder
    private func row(_ meal: Meal) -> some View {
        if let selection {
            let isOn = selection.wrappedValue.contains(meal.id)
            Button {
                if isOn { selection.wrappedValue.remove(meal.id) } else { selection.wrappedValue.insert(meal.id) }
            } label: {
                FoodLine(meal: meal) {
                    Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isOn ? Flow.fuel.solid : Color.borderStrong)
                        .contentTransition(.symbolEffect(.replace))
                }
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
            .accessibilityIdentifier("select-\(meal.foodName)")
        } else {
            Button { onEdit(meal) } label: {
                FoodLine(meal: meal) {
                    RoundedRectangle(cornerRadius: 2).fill(Flow.fuel.solid).frame(width: 4, height: 28)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit")
            .contextMenu { actions(meal) }
            .draggable(meal.id) {
                Text(meal.foodName)
                    .nfFont(.label)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(.surface, in: .capsule)
            }
        }
    }

    @ViewBuilder
    private func actions(_ meal: Meal) -> some View {
        Button("Edit", systemImage: "pencil") { onEdit(meal) }
        if !otherKinds.isEmpty {
            Menu("Move to", systemImage: "arrow.right") {
                ForEach(otherKinds) { other in
                    Button(other.rawValue) { onMove([meal], other) }
                }
            }
        }
        if let logAgainToday {
            Button("Log again today", systemImage: "arrow.uturn.forward") { logAgainToday(meal) }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { onDelete(meal) }
    }

    private func sameButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Same as yesterday · \(Int(dayBeforeCalories.rounded()).formatted()) kcal", systemImage: "arrow.uturn.forward")
                .nfFont(.caption)
                .foregroundStyle(Flow.fuel.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Flow.fuel.subtle, in: .capsule)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("sameAs-\(kind.rawValue)")
    }
}

/// A food in the diary: its name and calories, nothing more. The numbers are one tap away.
private struct FoodLine<Leading: View>: View {
    let meal: Meal
    @ViewBuilder let leading: Leading

    var body: some View {
        HStack(spacing: 12) {
            leading
                .frame(width: 24)
            Text(meal.foodName)
                .nfFont(.body)
                .foregroundStyle(.ink)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(Int(meal.calories.rounded())) kcal")
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
                .monospacedDigit()
        }
        .frame(minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// The top of the diary: what's left today as one number, or swipe for the rings; under both,
/// the three nutrients picked in the overview, what to do next, and the way into the overview.
private struct DiarySummary: View {
    let day: DayKey
    let isToday: Bool
    let eaten: Nutrition
    let targets: FuelTargets
    /// What the weekly check-in learned they burn a day, once it knows.
    var burned: Int?
    let nutrients: [FuelNutrient]
    let lines: [String]
    let onEdit: () -> Void

    /// The page last swiped to, kept between visits.
    @AppStorage("fuel.summaryPage") private var page = 0

    private static let pages = ["Left", "Rings"]

    private var remaining: Int { targets.calories - Int(eaten.calories.rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            HStack(alignment: .firstTextBaseline) {
                Text(isToday ? "Today’s energy" : "Energy")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Spacer()
                Button("Edit targets", action: onEdit)
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .underline()
            }

            VStack(spacing: 10) {
                TabView(selection: $page) {
                    left.tag(0)
                    rings.tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 124)
                dots
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("food \(Int(eaten.calories.rounded())), remaining \(remaining)")

            HStack(spacing: 12) {
                ForEach(nutrients) { nutrient(nutrient: $0) }
            }

            if !lines.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .nfFont(index == 0 ? .body : .caption)
                            .foregroundStyle(index == 0 ? Color.ink : Color.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            RowDivider()
            NavigationLink(value: FuelRoute.overview(day)) {
                HStack {
                    Text("More details")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    Text("Fiber, sugar, sodium, the week")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                }
                .frame(minHeight: 32)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("fuelOverview")
        }
        .panel()
        .haptic(.selection, trigger: page)
    }

    /// Which page is showing; tap a dot to go to it.
    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(Self.pages.indices, id: \.self) { index in
                Button { withAnimation(.nfBase) { page = index } } label: {
                    Capsule()
                        .fill(page == index ? Color.ink : Color.ink.opacity(0.2))
                        .frame(width: page == index ? 16 : 6, height: 6)
                        .padding(.vertical, 6)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Self.pages[index])
                .accessibilityAddTraits(page == index ? .isSelected : [])
                .accessibilityIdentifier("summaryPage-\(index)")
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.nfBase, value: page)
    }

    /// Consumed (split by where the calories came from), burned or goal, and remaining.
    private var rings: some View {
        let food = eaten.calories
        let goal = Double(max(targets.calories, 1))
        let macroCalories = max(eaten.protein * 4 + eaten.carbs * 4 + eaten.fats * 9, 1)
        let consumedShare = min(food / goal, 1)
        return HStack(spacing: 4) {
            SummaryRing(value: Int(food.rounded()).formatted(), label: "Consumed", segments: [
                (consumedShare * eaten.protein * 4 / macroCalories, Flow.fuel.text),
                (consumedShare * eaten.carbs * 4 / macroCalories, Flow.fuel.solid),
                (consumedShare * eaten.fats * 9 / macroCalories, Flow.fuel.solid.opacity(0.45)),
            ])
            if let burned {
                SummaryRing(value: burned.formatted(), label: "Burned", segments: [(1, Flow.train.solid)])
            } else {
                SummaryRing(value: targets.calories.formatted(), label: "Goal", segments: [(1, Flow.recover.solid)])
            }
            SummaryRing(value: remaining >= 0 ? remaining.formatted() : "−\((-remaining).formatted())",
                        label: remaining >= 0 ? "Remaining" : "Over",
                        segments: [(Double(max(remaining, 0)) / goal, remaining >= 0 ? Flow.fuel.solid : Color.danger)])
        }
    }

    /// What's left today in one large number, with how far along the day is under it.
    private var left: some View {
        let food = Int(eaten.calories.rounded())
        let over = remaining < 0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(abs(remaining).formatted())
                    .nfFont(.display)
                    .foregroundStyle(over ? Color.danger : Color.ink)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(remaining)))
                Text(over ? "kcal over" : "kcal left")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
            }
            FillBar(fraction: targets.calories > 0 ? Double(food) / Double(targets.calories) : 0,
                    color: over ? Color.danger : Flow.fuel.solid, track: Color.ink.opacity(0.06), height: 6)
            Text("\(food.formatted()) eaten of \(targets.calories.formatted())\(burned.map { ". You burn about \($0.formatted()) a day" } ?? "")")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .animation(.nfFill, value: remaining)
    }

    private func nutrient(nutrient: FuelNutrient) -> some View {
        let value = nutrient.eaten(eaten)
        let target = nutrient.target(targets)
        let over = nutrient.isLimit && value > Double(target)
        return VStack(alignment: .leading, spacing: 6) {
            Text(nutrient.title).nfFont(.caption).foregroundStyle(.inkMuted)
            Text("\(Int(value.rounded()).formatted()) / \(target.formatted()) \(nutrient.unit)")
                .nfFont(.label)
                .foregroundStyle(over ? Color.danger : Color.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            FillBar(fraction: target > 0 ? value / Double(target) : 0, color: over ? Color.danger : Flow.fuel.solid,
                    track: Color.ink.opacity(0.08), height: 5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A ring with a number in the middle and a label under it. `segments` split the ring by
/// color (each a fraction of the whole); a single segment is a plain progress ring.
private struct SummaryRing: View {
    let value: String
    let label: String
    let segments: [(Double, Color)]

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.ink.opacity(0.08), lineWidth: 9)
                ForEach(Array(segments.enumerated()), id: \.offset) { index, segment in
                    let start = segments.prefix(index).reduce(0) { $0 + $1.0 }
                    Circle()
                        .trim(from: min(start, 1), to: min(start + segment.0, 1))
                        .stroke(segment.1, style: StrokeStyle(lineWidth: 9, lineCap: .butt))
                        .rotationEffect(.degrees(-90))
                }
                VStack(spacing: 0) {
                    Text(value)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("kcal").nfFont(.caption).foregroundStyle(.inkMuted)
                }
                .padding(12)
            }
            .frame(width: 92, height: 92)
            Text(label).nfFont(.label).foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value) calories")
    }
}

/// The start of a saved meal made from a meal in the diary.
/// What can be done with the ticked foods, along the bottom in select mode.
private struct SelectionBar: View {
    let count: Int
    let onMove: (Meal.Kind) -> Void
    let onSave: () -> Void
    let onDelete: () -> Void

    @State private var confirmingDelete = false

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                ForEach(Meal.Kind.allCases) { kind in
                    Button(kind.rawValue) { onMove(kind) }
                }
            } label: {
                Label("Move", systemImage: "arrow.right")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("moveSelected")
            Button(action: onSave) {
                Label("Save as meal", systemImage: "bookmark")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("saveSelected")
            Button(role: .destructive) { confirmingDelete = true } label: {
                Label("Delete", systemImage: "trash")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .tint(.danger)
            .accessibilityIdentifier("deleteSelected")
        }
        .nfFont(.label)
        .tint(.ink)
        .labelStyle(.titleAndIcon)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .disabled(count == 0)
        .padding(.horizontal, Space.page)
        .padding(.vertical, 10)
        .background(.bar)
        .confirmationDialog(count == 1 ? "Delete 1 food?" : "Delete \(count) foods?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive, action: onDelete)
        }
    }
}

private struct SavedMealDraft: Identifiable {
    let id = UUID()
    let name: String
    let items: [SavedMeal.Item]
}
