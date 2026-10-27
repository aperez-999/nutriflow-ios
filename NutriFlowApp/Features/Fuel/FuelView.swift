import Charts
import SwiftUI

/// Fuel: today's eating against targets that follow the verdict, set out like a nutrition
/// label, with the meals of the day and the week behind it.
struct FuelView: View {
    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    let user: User

    @State private var foodEntry: FoodEntry?
    @State private var editingTargets = false
    @State private var savedCount = 0
    @State private var errorMessage: String?

    var body: some View {
        let summary = store.summary(goals: user.goals)
        let targets = FuelTargets.today(goals: user.goals, level: summary.readiness.level)
        let day = FuelDay(meals: store.meals, day: summary.day)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    if case .failed(let message) = store.phase {
                        ErrorNote(message: message)
                        Button("Try again") { Task { await store.load() } }
                            .buttonStyle(InkButtonStyle())
                    } else {
                        if let errorMessage {
                            ErrorNote(message: errorMessage)
                        }
                        header(eaten: day.eaten, targets: targets, level: summary.readiness.level)
                        HStack(spacing: 8) {
                            Button { foodEntry = .form(nil) } label: {
                                Label("Log a meal", systemImage: "plus")
                            }
                            .buttonStyle(InkButtonStyle())
                            Button { foodEntry = .scanner } label: {
                                Label("Scan", systemImage: "barcode.viewfinder")
                            }
                            .buttonStyle(OutlineButtonStyle())
                        }
                        NutritionLabel(eaten: day.eaten, targets: targets) { editingTargets = true }
                        meals(day)
                        WeekPanel(days: FuelDay.week(meals: store.meals, ending: summary.day),
                                  calorieTarget: targets.calories, proteinTarget: targets.protein)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .allowsHitTesting(store.phase != .loading)
                .animation(.nfBase, value: store.phase)
                .errorFeedback(errorMessage)
            }
            .background(.canvas)
            .refreshable { await store.load() }
            .toolbar { AccountMenu(user: user) }
            .sheet(isPresented: $editingTargets) {
                TargetsSheet(goals: user.goals) { try await store.updateGoals($0); savedCount += 1 }
            }
            .foodLogging($foodEntry, user: user) { savedCount += 1 }
        }
        .task { if store.phase != .loaded { await store.load() } }
        .sensoryFeedback(.success, trigger: savedCount)
    }

    private func header(eaten: Nutrition, targets: FuelTargets, level: Readiness.Level) -> some View {
        let left = targets.calories - Int(eaten.calories.rounded())
        return VStack(alignment: .leading, spacing: 8) {
            Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                .font(.nfLabel)
                .foregroundStyle(.inkMuted)
            Text(left >= 0 ? "\(left.formatted()) kcal left." : "\((-left).formatted()) kcal over.")
                .font(.nfHero)
                .foregroundStyle(Flow.fuel.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: Double(left)))
                .animation(.nfFill, value: left)
                .accessibilityAddTraits(.isHeader)
            Text(FuelTargets.note(goals: user.goals, level: level)
                 ?? "Your targets for today: \(targets.calories.formatted()) kcal and \(targets.protein) g protein.")
                .font(.nfBody)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func meals(_ day: FuelDay) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Meals")
                .font(.nfHeadline)
                .foregroundStyle(.ink)
                .padding(.bottom, 6)
            ForEach(Array(day.byKind.enumerated()), id: \.offset) { index, group in
                if index > 0 { Divider().overlay(Color.border) }
                MealGroup(kind: group.kind, meals: group.meals,
                          onAdd: { foodEntry = .form(group.kind) },
                          onDelete: { meal in delete(meal) })
            }
        }
        .panel()
        .animation(.nfBase, value: day)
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

/// Today as a nutrition label: heavy rules, calories first, then each macro against its target.
struct NutritionLabel: View {
    let eaten: Nutrition
    let targets: FuelTargets
    let onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Nutrition today")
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

            Rectangle().fill(.borderStrong).frame(height: 3)

            Text(split)
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
                .padding(.top, 8)
        }
        .panel()
    }

    /// Where today's calories came from so far.
    private var split: String {
        let protein = eaten.protein * 4, carbs = eaten.carbs * 4, fats = eaten.fats * 9
        let total = protein + carbs + fats
        guard total > 0 else { return "Log a meal to see where your calories come from." }
        let percent = { (part: Double) in Int((part / total * 100).rounded()) }
        return "So far: \(percent(protein))% of calories from protein, \(percent(carbs))% from carbs, \(percent(fats))% from fat."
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

/// One meal of the day: its subtotal, its foods, and a + to add to it.
private struct MealGroup: View {
    let kind: Meal.Kind
    let meals: [Meal]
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
            ForEach(meals) { meal in
                LogRow(
                    flow: .fuel,
                    title: meal.foodName,
                    // Non-breaking spaces keep each number with its unit when the line wraps.
                    detail: "\(meal.protein.rounded().fieldText)\u{00A0}g protein, \(meal.carbs.rounded().fieldText)\u{00A0}g carbs, \(meal.fats.rounded().fieldText)\u{00A0}g fat",
                    figure: "\(Int(meal.calories.rounded())) kcal"
                ) { onDelete(meal) }
                .transition(.nfArrive)
            }
        }
        .padding(.vertical, 6)
    }
}

/// The last seven days: calories per day against today's target, and how often protein landed.
private struct WeekPanel: View {
    let days: [FuelDay]
    let calorieTarget: Int
    let proteinTarget: Int

    var body: some View {
        let logged = days.filter { $0.eaten.calories > 0 }
        let average = logged.isEmpty ? 0 : Int((logged.reduce(0) { $0 + $1.eaten.calories } / Double(logged.count)).rounded())
        let proteinDays = days.filter { $0.eaten.protein >= Double(proteinTarget) * 0.9 }.count

        VStack(alignment: .leading, spacing: 12) {
            Text("This week")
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
            .accessibilityLabel("Calories for the last seven days")

            Text(logged.isEmpty
                 ? "Your week fills in as you log."
                 : "\(average.formatted()) kcal a day on the days you logged. Protein target reached on \(proteinDays) of 7 days.")
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panel()
    }
}
