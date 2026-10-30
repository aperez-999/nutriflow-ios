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
    @State private var loggingWeight = false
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
            }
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
        }
        .sensoryFeedback(.success, trigger: savedCount)
        .sensoryFeedback(.selection, trigger: selectedDay)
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

    private func meals(_ fuel: FuelDay, today: DayKey) -> some View {
        VStack(alignment: .leading, spacing: Space.group) {
            let dayBefore = FuelDay(meals: store.meals, day: fuel.day.adding(days: -1))
            ForEach(Array(fuel.byKind.enumerated()), id: \.offset) { _, group in
                let before = dayBefore.byKind.first { $0.kind == group.kind }?.meals ?? []
                MealGroup(kind: group.kind, meals: group.meals,
                          logAgainToday: fuel.day != today ? { logAgain($0, on: today) } : nil,
                          sameAsDayBefore: group.meals.isEmpty && !before.isEmpty ? { copy(before, to: fuel.day) } : nil,
                          dayBeforeCalories: before.reduce(0) { $0 + $1.calories },
                          onAdd: { foodEntry = .form(group.kind, on: fuel.day) },
                          onDelete: { delete($0) })
                    .panel()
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

    /// Monday to Sunday of the selected day's week.
    private var week: [DayKey] {
        let weekday = Calendar.current.component(.weekday, from: selected.startDate())
        let monday = selected.adding(days: -((weekday + 5) % 7))
        return (0..<7).map { monday.adding(days: $0) }
    }

    /// Two weeks ahead is as far as planning goes.
    private var maxDay: DayKey { today.adding(days: 14) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                Text(label)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                    .contentTransition(.opacity)
                Spacer()
                if selected != today {
                    Button("Today") { onSelect(today) }
                        .font(.nfLabel)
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
                    .font(.nfCaption)
                    .foregroundStyle(isSelected ? Color.onInk : Color.inkMuted)
                Text(date.formatted(.dateTime.day()))
                    .font(.custom("BigShoulders-ExtraBold", size: 20, relativeTo: .headline))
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

/// One meal of the day, as a food diary has it: + to add, its name and totals, and its foods
/// under a header that opens and closes.
private struct MealGroup: View {
    let kind: Meal.Kind
    let meals: [Meal]
    /// On other days, a meal can be logged again today.
    let logAgainToday: ((Meal) -> Void)?
    /// When this meal is empty and the day before had it: log the same again.
    var sameAsDayBefore: (() -> Void)?
    var dayBeforeCalories: Double = 0
    let onAdd: () -> Void
    let onDelete: (Meal) -> Void

    @State private var isOpen: Bool?

    private var open: Bool { isOpen ?? !meals.isEmpty }

    private var total: Nutrition {
        meals.reduce(.zero) {
            Nutrition(calories: $0.calories + $1.calories, protein: $0.protein + $1.protein,
                      carbs: $0.carbs + $1.carbs, fats: $0.fats + $1.fats)
        }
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
                Button { withAnimation(.nfBase) { isOpen = !open } } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(kind.rawValue)
                                .font(.nfHeadline)
                                .foregroundStyle(.ink)
                            Text(meals.isEmpty ? "Nothing yet" : "\(Int(total.calories.rounded()).formatted()) kcal · P \(total.protein.rounded().fieldText) · C \(total.carbs.rounded().fieldText) · F \(total.fats.rounded().fieldText) g")
                                .font(.nfCaption)
                                .foregroundStyle(.inkMuted)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                        Spacer(minLength: 4)
                        if !meals.isEmpty {
                            Image(systemName: "chevron.down")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.inkMuted)
                                .rotationEffect(.degrees(open ? 180 : 0))
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(meals.isEmpty)
                .accessibilityAddTraits(.isHeader)
            }
            if let sameAsDayBefore {
                sameButton(sameAsDayBefore).padding(.top, 10)
            }
            if open && !meals.isEmpty {
                VStack(spacing: 0) {
                    ForEach(meals) { meal in
                        RowDivider()
                        row(meal)
                    }
                }
                .padding(.top, 8)
                .transition(.nfArrive)
            }
        }
    }

    private func row(_ meal: Meal) -> some View {
        LogRow(
            flow: .fuel,
            title: meal.foodName,
            detail: meal.macroLine,
            figure: "\(Int(meal.calories.rounded())) kcal",
            extra: logAgainToday.map { run in .init(title: "Log again today", systemImage: "arrow.uturn.forward") { run(meal) } }
        ) { onDelete(meal) }
    }

    private func sameButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Same as yesterday · \(Int(dayBeforeCalories.rounded()).formatted()) kcal", systemImage: "arrow.uturn.forward")
                .font(.nfCaption)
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

/// The top of the diary. Swipe between calories as rings and as goal − food = remaining; under
/// both, the three nutrients picked in the overview, one line on what to do next, and the way
/// into the overview.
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

    private static let pages = ["Rings", "Remaining"]

    private var remaining: Int { targets.calories - Int(eaten.calories.rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            HStack(alignment: .firstTextBaseline) {
                Text(isToday ? "Today’s energy" : "Energy")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Spacer()
                Button("Edit targets", action: onEdit)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()
            }

            VStack(spacing: 10) {
                TabView(selection: $page) {
                    rings.tag(0)
                    equation.tag(1)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: 128)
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
                            .font(index == 0 ? .nfBody : .nfCaption)
                            .foregroundStyle(index == 0 ? Color.ink : Color.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            RowDivider()
            NavigationLink(value: FuelRoute.overview(day)) {
                HStack {
                    Text("More details")
                        .font(.nfLabel)
                        .foregroundStyle(.ink)
                    Text("Fiber, sugar, sodium, the week")
                        .font(.nfCaption)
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
        .sensoryFeedback(.selection, trigger: page)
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

    /// Goal − food = remaining, with calories as a bar under it.
    private var equation: some View {
        let food = Int(eaten.calories.rounded())
        return VStack(spacing: Space.group) {
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                figure(targets.calories.formatted(), "Goal")
                sign("−")
                figure(food.formatted(), "Food")
                sign("=")
                VStack(spacing: 2) {
                    Text(remaining >= 0 ? remaining.formatted() : "−\((-remaining).formatted())")
                        .font(.nfFigure)
                        .foregroundStyle(remaining >= 0 ? Flow.fuel.text : Color.danger)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText(value: Double(remaining)))
                    Text(remaining >= 0 ? "Remaining" : "Over")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
                .frame(maxWidth: .infinity)
            }
            FillBar(fraction: targets.calories > 0 ? Double(food) / Double(targets.calories) : 0,
                    color: remaining >= 0 ? Flow.fuel.solid : Color.danger, track: Color.ink.opacity(0.08), height: 10)
        }
        .frame(maxHeight: .infinity)
        .animation(.nfFill, value: remaining)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.nfHeadline)
                .foregroundStyle(.ink)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity)
    }

    private func sign(_ text: String) -> some View {
        Text(text).font(.nfLabel).foregroundStyle(.inkMuted)
    }

    private func nutrient(nutrient: FuelNutrient) -> some View {
        let value = nutrient.eaten(eaten)
        let target = nutrient.target(targets)
        let over = nutrient.isLimit && value > Double(target)
        return VStack(alignment: .leading, spacing: 6) {
            Text(nutrient.title).font(.nfCaption).foregroundStyle(.inkMuted)
            Text("\(Int(value.rounded()).formatted()) / \(target.formatted()) \(nutrient.unit)")
                .font(.nfLabel)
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
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("kcal").font(.nfCaption).foregroundStyle(.inkMuted)
                }
                .padding(12)
            }
            .frame(width: 92, height: 92)
            Text(label).font(.nfLabel).foregroundStyle(.ink)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) \(value) calories")
    }
}
