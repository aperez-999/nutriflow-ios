import Charts
import SwiftUI

/// Fuel: any day's eating against its targets, set out like a nutrition label. Today's
/// targets follow the verdict, and Fuel always says what to eat next. Past days can be
/// reviewed and added to; future days planned.
struct FuelView: View {
    @Environment(TodayStore.self) private var store
    let user: User

    @State private var selectedDay: DayKey?
    @State private var foodEntry: FoodEntry?
    @State private var editingTargets = false
    @State private var loggingWeight = false
    @State private var savedCount = 0
    @State private var errorMessage: String?

    var body: some View {
        let summary = store.summary(goals: user.goals)
        let today = summary.day
        let day = selectedDay ?? today
        let isToday = day == today
        // Only today has a verdict; other days measure against the everyday targets.
        let targets = isToday ? FuelTargets.today(goals: user.goals, level: summary.readiness.level) : FuelTargets(goals: user.goals)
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
                            header(fuel: fuel, targets: targets, today: today, level: summary.readiness.level, checkIn: summary.checkIn)
                            actions(day: day, isToday: isToday)
                            NutritionLabel(title: isToday ? "Nutrition today" : "Nutrition", eaten: fuel.eaten, targets: targets) {
                                editingTargets = true
                            }
                            MacroDonut(eaten: fuel.eaten, targets: targets)
                            meals(fuel, today: today)
                        }
                        .id(day)
                        .transition(.nfArrive)
                        if isToday {
                            WeeklyCheckInPanel(energy: store.energy, weighIns: store.weighIns,
                                               currentTarget: user.goals.dailyCalories,
                                               onLogWeight: { loggingWeight = true },
                                               onUseTarget: useTarget)
                        }
                        WeekPanel(days: FuelDay.week(meals: store.meals, ending: day),
                                  calorieTarget: FuelTargets(goals: user.goals).calories,
                                  proteinTarget: targets.protein)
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

    private func header(fuel: FuelDay, targets: FuelTargets, today: DayKey, level: Readiness.Level, checkIn: CheckIn?) -> some View {
        let eaten = Int(fuel.eaten.calories.rounded())
        let left = targets.calories - eaten
        let title: String
        let lines: [String]
        if fuel.day == today {
            title = left >= 0 ? "\(left.formatted()) kcal left." : "\((-left).formatted()) kcal over."
            lines = [
                FuelAdvice.next(eaten: fuel.eaten, targets: targets, level: level,
                                hour: Calendar.current.component(.hour, from: .now)),
                FuelTargets.note(goals: user.goals, level: level, checkIn: checkIn),
            ].compactMap { $0 }
        } else if fuel.day < today {
            title = "\(eaten.formatted()) kcal eaten."
            lines = ["Against your everyday target of \(targets.calories.formatted()) kcal. Add anything you forgot with +."]
        } else {
            title = "Planning ahead."
            lines = ["Meals you add here count on that day. Its targets follow that morning’s verdict."]
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.nfHero)
                .foregroundStyle(Flow.fuel.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: Double(left)))
                .animation(.nfFill, value: left)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                Text(line)
                    .font(index == 0 ? .nfBody : .nfCaption)
                    .foregroundStyle(index == 0 ? Color.ink : Color.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func actions(day: DayKey, isToday: Bool) -> some View {
        HStack(spacing: 8) {
            Button { foodEntry = .form(nil, on: day) } label: {
                Label(isToday ? "Log a meal" : "Add a meal", systemImage: "plus")
            }
            .buttonStyle(InkButtonStyle())
            if isToday {
                Button { foodEntry = .scanner } label: {
                    Label("Scan", systemImage: "barcode.viewfinder")
                }
                .buttonStyle(OutlineButtonStyle())
            }
        }
    }

    private func meals(_ fuel: FuelDay, today: DayKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Meals")
                .font(.nfHeadline)
                .foregroundStyle(.ink)
                .padding(.bottom, 6)
            let dayBefore = FuelDay(meals: store.meals, day: fuel.day.adding(days: -1))
            ForEach(Array(fuel.byKind.enumerated()), id: \.offset) { index, group in
                if index > 0 { Divider().overlay(Color.border) }
                let before = dayBefore.byKind.first { $0.kind == group.kind }?.meals ?? []
                MealGroup(kind: group.kind, meals: group.meals,
                          logAgainToday: fuel.day != today ? { logAgain($0, on: today) } : nil,
                          sameAsDayBefore: group.meals.isEmpty && !before.isEmpty ? { copy(before, to: fuel.day) } : nil,
                          dayBeforeCalories: before.reduce(0) { $0 + $1.calories },
                          onAdd: { foodEntry = .form(group.kind, on: fuel.day) },
                          onDelete: { delete($0) })
            }
        }
        .panel()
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

    /// Takes the weekly check-in's calories as the everyday target.
    private func useTarget(_ calories: Int) {
        errorMessage = nil
        var goals = user.goals
        goals.dailyCalories = calories
        Task {
            do {
                try await store.updateGoals(goals)
                await store.loadWeight()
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

// MARK: - Nutrition label

/// A day as a nutrition label: heavy rules, calories first, then each macro against its target.
struct NutritionLabel: View {
    var title = "Nutrition today"
    let eaten: Nutrition
    let targets: FuelTargets
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Spacer()
                Button("Edit targets", action: onEdit)
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()
            }
            .padding(.bottom, 10)

            Rectangle().fill(.borderStrong).frame(height: 6)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Calories")
                        .font(.nfHeadline)
                        .foregroundStyle(.ink)
                    Spacer()
                    CountingNumber(value: Int(eaten.calories.rounded()))
                        .foregroundStyle(.ink)
                    Text("/ \(targets.calories.formatted())")
                        .font(.nfLabel)
                        .foregroundStyle(.inkMuted)
                }
                FillBar(fraction: fraction(eaten.calories, targets.calories), color: Flow.fuel.solid,
                        track: Color.ink.opacity(0.08), height: 10)
            }
            .padding(.vertical, 12)

            Rectangle().fill(.borderStrong).frame(height: 3)

            MacroRow(name: "Protein", eaten: eaten.protein, target: targets.protein)
            Divider().overlay(Color.border)
            MacroRow(name: "Carbs", eaten: eaten.carbs, target: targets.carbs)
            Divider().overlay(Color.border)
            MacroRow(name: "Fat", eaten: eaten.fats, target: targets.fats)
            Divider().overlay(Color.border)
            MacroRow(name: "Fiber", eaten: eaten.fiber, target: targets.fiber)

            Rectangle().fill(.borderStrong).frame(height: 3)
        }
        .panel()
    }

    private func fraction(_ value: Double, _ target: Int) -> Double {
        target > 0 ? value / Double(target) : 0
    }
}

private struct MacroRow: View {
    let name: String
    let eaten: Double
    let target: Int

    var body: some View {
        let left = target - Int(eaten.rounded())
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(name)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Text("\(Int(eaten.rounded())) of \(target) g")
                    .font(.nfLabel)
                    .foregroundStyle(.inkMuted)
                    .contentTransition(.numericText(value: eaten))
                Spacer()
                Text(left >= 0 ? "\(left) g left" : "\(-left) g over")
                    .font(.nfCaption)
                    .foregroundStyle(left >= 0 ? Flow.fuel.text : Color.inkMuted)
            }
            FillBar(fraction: target > 0 ? eaten / Double(target) : 0, color: Flow.fuel.solid,
                    track: Color.ink.opacity(0.08), height: 6)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Macro donut

/// Where the day's calories came from, beside the split the targets aim for.
private struct MacroDonut: View {
    let eaten: Nutrition
    let targets: FuelTargets

    private struct Slice: Identifiable {
        let name: String
        let calories: Double
        let target: Double
        let color: Color
        var id: String { name }
    }

    private var slices: [Slice] {
        [
            Slice(name: "Protein", calories: eaten.protein * 4, target: Double(targets.protein * 4), color: Flow.fuel.text),
            Slice(name: "Carbs", calories: eaten.carbs * 4, target: Double(targets.carbs * 4), color: Flow.fuel.solid),
            Slice(name: "Fat", calories: eaten.fats * 9, target: Double(targets.fats * 9), color: Flow.fuel.solid.opacity(0.4)),
        ]
    }

    var body: some View {
        let total = slices.reduce(0) { $0 + $1.calories }
        let targetTotal = max(slices.reduce(0) { $0 + $1.target }, 1)
        HStack(spacing: 20) {
            ZStack {
                // Until something is logged, the ring shows the split the targets aim for, faded.
                Chart(slices) { slice in
                    SectorMark(angle: .value("Calories", total > 0 ? slice.calories : slice.target),
                               innerRadius: .ratio(0.62), angularInset: 1.5)
                        .foregroundStyle(slice.color)
                        .cornerRadius(3)
                        .opacity(total > 0 ? 1 : 0.3)
                }
                .chartLegend(.hidden)
                VStack(spacing: 0) {
                    Text(Int(total.rounded()), format: .number)
                        .font(.custom("BigShoulders-ExtraBold", size: 26, relativeTo: .title2))
                        .foregroundStyle(.ink)
                    Text("kcal")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .frame(width: 120, height: 120)
            .animation(.nfFill, value: total)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("Where it came from")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                ForEach(slices) { slice in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(slice.color).frame(width: 10, height: 10)
                        Text(slice.name)
                            .font(.nfLabel)
                            .foregroundStyle(.ink)
                        Spacer(minLength: 4)
                        Text(total > 0 ? "\(percent(slice.calories, of: total))%" : "–")
                            .font(.nfLabel)
                            .foregroundStyle(.ink)
                        Text("aim \(percent(slice.target, of: targetTotal))%")
                            .font(.nfCaption)
                            .foregroundStyle(.inkMuted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .panel()
    }

    private func percent(_ part: Double, of total: Double) -> Int {
        Int((part / total * 100).rounded())
    }
}

// MARK: - Meals

/// One meal of the day: its subtotal, its foods, and a + to add to it.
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

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(kind.rawValue)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                if !meals.isEmpty {
                    Text("\(Int(meals.reduce(0) { $0 + $1.calories }.rounded()).formatted()) kcal")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                }
                Spacer()
                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.ink)
                        .frame(width: 30, height: 30)
                        .overlay(Circle().strokeBorder(.border))
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Add to \(kind.rawValue.lowercased())")
            }
            if let sameAsDayBefore {
                Button(action: sameAsDayBefore) {
                    Label("Same as the day before, \(Int(dayBeforeCalories.rounded()).formatted()) kcal", systemImage: "arrow.uturn.forward")
                        .font(.nfCaption)
                        .foregroundStyle(Flow.fuel.text)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Flow.fuel.subtle, in: .capsule)
                }
                .buttonStyle(PressableStyle())
                .padding(.bottom, 6)
                .accessibilityIdentifier("sameAs-\(kind.rawValue)")
            }
            ForEach(meals) { meal in
                LogRow(
                    flow: .fuel,
                    title: meal.foodName,
                    // Non-breaking spaces keep each number with its unit when the line wraps.
                    detail: meal.macroLine,
                    figure: "\(Int(meal.calories.rounded())) kcal",
                    extra: logAgainToday.map { run in .init(title: "Log again today", systemImage: "arrow.uturn.forward") { run(meal) } }
                ) { onDelete(meal) }
                .transition(.nfArrive)
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: - Week

/// The seven days ending on the selected day: calories against the everyday target, and how
/// often protein landed.
private struct WeekPanel: View {
    let days: [FuelDay]
    let calorieTarget: Int
    let proteinTarget: Int

    var body: some View {
        let logged = days.filter { $0.eaten.calories > 0 }
        let average = logged.isEmpty ? 0 : Int((logged.reduce(0) { $0 + $1.eaten.calories } / Double(logged.count)).rounded())
        let proteinDays = days.filter { $0.eaten.protein >= Double(proteinTarget) * 0.9 }.count

        VStack(alignment: .leading, spacing: 12) {
            Text("7 days to \(days.last.map { $0.day.startDate().formatted(.dateTime.month(.abbreviated).day()) } ?? "")")
                .font(.nfHeadline)
                .foregroundStyle(.ink)
            Chart {
                ForEach(days, id: \.day) { day in
                    BarMark(
                        x: .value("Day", day.day.startDate(), unit: .day),
                        y: .value("Calories", day.eaten.calories)
                    )
                    .foregroundStyle(day.day == days.last?.day ? Flow.fuel.solid : Flow.fuel.solid.opacity(0.45))
                    .clipShape(.rect(cornerRadius: 3))
                }
                RuleMark(y: .value("Target", calorieTarget))
                    .foregroundStyle(Color.ink.opacity(0.6))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow))
                        .font(.nfCaption)
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Color.border)
                    AxisValueLabel().font(.nfCaption)
                }
            }
            .frame(height: 160)
            .accessibilityLabel("Calories for seven days")

            Text(logged.isEmpty
                 ? "These days fill in as you log."
                 : "\(average.formatted()) kcal a day on the days you logged. Protein target reached on \(proteinDays) of 7 days.")
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panel()
    }
}
