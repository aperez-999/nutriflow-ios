import Charts
import SwiftUI

/// Everything past the summary, for a day: every nutrient against its target, where the
/// calories came from, the week around it, and which three nutrients the summary shows.
struct FuelOverviewView: View {
    @Environment(TodayStore.self) private var store
    let user: User
    let day: DayKey

    @AppStorage(FuelNutrient.storageKey) private var picked = FuelNutrient.standardValue

    var body: some View {
        let summary = store.summary(goals: user.goals)
        let targets = FuelTargets.on(day, today: summary.day, goals: user.goals, level: summary.readiness.level)
        let fuel = FuelDay(meals: store.meals, day: day)

        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                NutritionLabel(title: "Nutrients", eaten: fuel.eaten, targets: targets)
                MacroDonut(eaten: fuel.eaten, targets: targets)
                WeekPanel(days: FuelDay.week(meals: store.meals, ending: day),
                          calorieTarget: FuelTargets(goals: user.goals).calories,
                          proteinTarget: targets.protein)
                summaryPicker
            }
            .screenPadding()
        }
        .background(.canvas)
        .navigationTitle(day == summary.day ? "Today" : day.startDate().formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
        .navigationBarTitleDisplayMode(.inline)
        .haptic(.selection, trigger: picked)
    }

    /// Three nutrients for the summary: tap one to swap it in for the oldest pick.
    private var summaryPicker: some View {
        let chosen = FuelNutrient.list(picked)
        return VStack(alignment: .leading, spacing: 0) {
            Text("On the summary")
                .nfFont(.headline)
                .foregroundStyle(.ink)
            Text("Pick the three you want to see first.")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .padding(.top, 2)
                .padding(.bottom, 8)
            ForEach(FuelNutrient.allCases) { nutrient in
                let isOn = chosen.contains(nutrient)
                RowDivider()
                Button {
                    picked = FuelNutrient.toggling(nutrient, in: chosen).map(\.rawValue).joined(separator: ",")
                } label: {
                    HStack {
                        Text(nutrient.title)
                            .nfFont(.body)
                            .foregroundStyle(.ink)
                        Spacer()
                        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isOn ? Flow.fuel.solid : Color.borderStrong)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("show-\(nutrient.rawValue)")
            }
        }
        .panel()
    }
}

/// A nutrient the diary can show on its summary.
enum FuelNutrient: String, CaseIterable, Identifiable {
    case protein, carbs, fat, fiber, sugar, sodium

    static let storageKey = "fuel.summaryNutrients"
    static let standard: [FuelNutrient] = [.protein, .carbs, .fat]
    static let standardValue = "protein,carbs,fat"

    /// The stored picks, at most three; the macros when nothing is stored.
    static func list(_ stored: String) -> [FuelNutrient] {
        let picks = stored.split(separator: ",").compactMap { FuelNutrient(rawValue: String($0)) }
        return picks.isEmpty ? standard : Array(picks.prefix(3))
    }

    /// Turns one off, or on in place of the oldest when three are already on. One always stays.
    static func toggling(_ nutrient: FuelNutrient, in chosen: [FuelNutrient]) -> [FuelNutrient] {
        if chosen.contains(nutrient) {
            return chosen.count > 1 ? chosen.filter { $0 != nutrient } : chosen
        }
        return Array((chosen + [nutrient]).suffix(3))
    }

    var id: String { rawValue }

    var title: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    var unit: String { self == .sodium ? "mg" : "g" }

    /// The macros as a letter, the rest by name, for a meal's totals line.
    var short: String {
        switch self {
        case .protein: "P"
        case .carbs: "C"
        case .fat: "F"
        default: title
        }
    }

    /// Sugar and sodium are limits to stay under, not targets to reach.
    var isLimit: Bool { self == .sugar || self == .sodium }

    /// Its dot in the diary: the three main nutrients each their own, the rest quiet.
    var color: Color {
        switch self {
        case .protein: Flow.train.solid
        case .carbs: Flow.fuel.solid
        case .fat: Flow.recover.solid
        case .fiber, .sugar, .sodium: .inkMuted
        }
    }

    func eaten(_ nutrition: Nutrition) -> Double {
        switch self {
        case .protein: nutrition.protein
        case .carbs: nutrition.carbs
        case .fat: nutrition.fats
        case .fiber: nutrition.fiber
        case .sugar: nutrition.sugar
        case .sodium: nutrition.sodium
        }
    }

    func target(_ targets: FuelTargets) -> Int {
        switch self {
        case .protein: targets.protein
        case .carbs: targets.carbs
        case .fat: targets.fats
        case .fiber: targets.fiber
        case .sugar: targets.sugar
        case .sodium: targets.sodium
        }
    }
}

// MARK: - Nutrition label

/// A day as a nutrition label: heavy rules, calories first, then each nutrient against its target.
struct NutritionLabel: View {
    var title = "Nutrition today"
    let eaten: Nutrition
    let targets: FuelTargets

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .padding(.bottom, 10)

            Rectangle().fill(.borderStrong).frame(height: 6)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Calories")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Spacer()
                    CountingNumber(value: Int(eaten.calories.rounded()))
                        .foregroundStyle(.ink)
                    Text("/ \(targets.calories.formatted())")
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                }
                FillBar(fraction: targets.calories > 0 ? eaten.calories / Double(targets.calories) : 0,
                        color: Flow.fuel.solid, track: Color.ink.opacity(0.08), height: 10)
            }
            .padding(.vertical, 12)

            Rectangle().fill(.borderStrong).frame(height: 3)

            ForEach(Array(FuelNutrient.allCases.enumerated()), id: \.element) { index, nutrient in
                if index > 0 { Divider().overlay(Color.border) }
                NutrientRow(nutrient: nutrient, eaten: nutrient.eaten(eaten), target: nutrient.target(targets))
            }

            Rectangle().fill(.borderStrong).frame(height: 3)
        }
        .panel()
    }
}

private struct NutrientRow: View {
    let nutrient: FuelNutrient
    let eaten: Double
    let target: Int

    var body: some View {
        let left = target - Int(eaten.rounded())
        let unit = nutrient.unit
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(nutrient.title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text("\(Int(eaten.rounded()).formatted()) of \(target.formatted()) \(unit)\(nutrient.isLimit ? " max" : "")")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .contentTransition(.numericText(value: eaten))
                Spacer()
                Text(left >= 0 ? "\(left.formatted()) \(unit) left" : "\((-left).formatted()) \(unit) over")
                    .nfFont(.caption)
                    .foregroundStyle(left >= 0 ? Flow.fuel.text : nutrient.isLimit ? Color.danger : Color.inkMuted)
            }
            FillBar(fraction: target > 0 ? eaten / Double(target) : 0,
                    color: left < 0 && nutrient.isLimit ? Color.danger : Flow.fuel.solid,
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
                        .nfFont(.number(26, relativeTo: .title2))
                        .foregroundStyle(.ink)
                    Text("kcal")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
            }
            .frame(width: 120, height: 120)
            .animation(.nfFill, value: total)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 10) {
                Text("Where it came from")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                ForEach(slices) { slice in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(slice.color).frame(width: 10, height: 10)
                        Text(slice.name)
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        Spacer(minLength: 4)
                        Text(total > 0 ? "\(percent(slice.calories, of: total))%" : "–")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        Text("aim \(percent(slice.target, of: targetTotal))%")
                            .nfFont(.caption)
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

// MARK: - Week

/// The seven days ending on the selected day: calories against the everyday target, and how
/// often protein landed.
private struct WeekPanel: View {
    let days: [FuelDay]
    let calorieTarget: Int
    let proteinTarget: Int
    @Environment(\.textScale) private var textScale

    var body: some View {
        let logged = days.filter { $0.eaten.calories > 0 }
        let average = logged.isEmpty ? 0 : Int((logged.reduce(0) { $0 + $1.eaten.calories } / Double(logged.count)).rounded())
        let proteinDays = days.filter { $0.eaten.protein >= Double(proteinTarget) * 0.9 }.count

        VStack(alignment: .leading, spacing: 12) {
            Text("7 days to \(days.last.map { $0.day.startDate().formatted(.dateTime.month(.abbreviated).day()) } ?? "")")
                .nfFont(.headline)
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
                        .font(NFFont.caption.font(scale: textScale))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading) { _ in
                    AxisGridLine().foregroundStyle(Color.border)
                    AxisValueLabel().font(NFFont.caption.font(scale: textScale))
                }
            }
            .frame(height: 160)
            .accessibilityLabel("Calories for seven days")

            Text(logged.isEmpty
                 ? "These days fill in as you log."
                 : "\(average.formatted()) kcal a day on the days you logged. Protein target reached on \(proteinDays) of 7 days.")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panel()
    }
}
