import Charts
import SwiftUI

/// Weight at the foot of the diary: the last weigh-in, where it's heading in a line, and a way to log.
/// A tap opens the timeline.
struct WeightCard: View {
    let weighIns: [WeighIn]
    let plan: WeightPlan
    let onLogWeight: () -> Void

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue

    private var units: UnitSystem { UnitSystem(rawValue: system) ?? .metric }

    var body: some View {
        SettingsSection(title: "Weight") {
            NavigationLink(value: FuelRoute.weight) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        if let latest = weighIns.first?.kg {
                            Text(WeightUnit.display(latest, system: units))
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                        } else {
                            Text("No weigh-ins yet")
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                        }
                        Text(plan.headline)
                            .nfFont(.caption)
                            .foregroundStyle(plan.status == .offTrack ? Flow.train.text : .inkMuted)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 8)
                    WeightSparkline(weighIns: weighIns)
                        .frame(width: 72, height: 28)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.inkMuted)
                }
                .padding(.vertical, 16)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("weightTimeline")
            RowDivider()
            Button(action: onLogWeight) {
                Label("Log weight", systemImage: "plus")
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("logWeight")
        }
    }
}

/// Places Fuel can open.
enum FuelRoute: Hashable {
    case weight
    case overview(DayKey)
}

/// The last four weeks of weigh-ins as a small line.
private struct WeightSparkline: View {
    let weighIns: [WeighIn]

    var body: some View {
        let first = DayKey(.now).adding(days: -27)
        let recent = weighIns.filter { $0.dayKey >= first }.sorted { $0.dayKey < $1.dayKey }
        if recent.count >= 2 {
            Chart(recent) { weighIn in
                LineMark(x: .value("Day", weighIn.dayKey.startDate()), y: .value("Weight", weighIn.kg))
                    .foregroundStyle(Flow.fuel.solid)
                    .interpolationMethod(.monotone)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: .automatic(includesZero: false))
            .accessibilityHidden(true)
        }
    }
}

/// The weight timeline: every weigh-in over a month, three months or all of them, the goal as a
/// line, where the trend is heading, and what to change if it isn't heading the right way.
struct WeightTimelineView: View {
    @Environment(TodayStore.self) private var store
    @Environment(SessionStore.self) private var session
    let user: User

    private enum Range: String, CaseIterable, Hashable { case month = "1 month", quarter = "3 months", all = "All" }

    @AppStorage(UnitSystem.storageKey) private var system = UnitSystem.current.rawValue
    @State private var range = Range.month
    /// Where a finger is on the chart.
    @State private var touched: Date?
    @State private var loggingWeight = false
    /// A past weigh-in being fixed.
    @State private var editing: WeighIn?
    @State private var showsAllEntries = false
    @State private var goalText = ""
    @State private var errorMessage: String?

    private var units: UnitSystem { UnitSystem(rawValue: system) ?? .metric }

    private var shown: [WeighIn] {
        let days = switch range { case .month: 30; case .quarter: 90; case .all: 3650 }
        let first = DayKey(.now).adding(days: -days)
        return store.weighIns.filter { $0.dayKey >= first }.sorted { $0.dayKey < $1.dayKey }
    }

    /// The weigh-in nearest the finger.
    private var picked: WeighIn? {
        guard let touched else { return nil }
        return shown.min { abs($0.dayKey.startDate().timeIntervalSince(touched)) < abs($1.dayKey.startDate().timeIntervalSince(touched)) }
    }

    private var plan: WeightPlan {
        WeightPlan(energy: store.energy, goalKg: user.body.goalKg, aboutGoal: user.about.goal,
                   currentTarget: user.goals.dailyCalories, system: units)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                VStack(alignment: .leading, spacing: Space.group) {
                    ChoiceBar(label: "Show", options: Range.allCases, selection: $range, title: \.rawValue)
                    chart
                    stats
                }
                .panel()

                advicePanel
                entries
                goal
            }
            .screenPadding()
            .errorFeedback(errorMessage)
            .animation(.nfBase, value: range)
        }
        .themedBackground()
        .navigationTitle("Weight")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Log weight", systemImage: "plus") { loggingWeight = true }
                    .tint(.ink)
            }
        }
        .sheet(item: $editing) { weighIn in
            WeightSheet(current: weighIn.kg, day: weighIn.dayKey) {
                try await store.saveWeight(kg: $0, on: weighIn.dayKey); Toaster.shared.show("Weigh-in updated")
            }
        }
        .sheet(isPresented: $loggingWeight) {
            WeightSheet(current: store.todaysWeight?.kg) { try await store.saveWeight(kg: $0); Toaster.shared.show("Weight saved") }
        }
        .onAppear {
            goalText = user.body.goalKg.map { WeightUnit.typed(fromKilograms: $0, system: units).fieldText } ?? ""
        }
    }

    /// Every weigh-in, newest first: tap one to fix it, or hold it to delete it.
    @ViewBuilder
    private var entries: some View {
        let all = store.weighIns.sorted { $0.dayKey > $1.dayKey }
        if !all.isEmpty {
            let list = showsAllEntries ? all : Array(all.prefix(5))
            SettingsSection(title: "Weigh-ins") {
                ForEach(list) { weighIn in
                    if weighIn.id != list.first?.id { RowDivider() }
                    Button { editing = weighIn } label: {
                        HStack {
                            Text(weighIn.dayKey.startDate().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                .nfFont(.body)
                                .foregroundStyle(.ink)
                            Spacer()
                            Text(WeightUnit.display(weighIn.kg, system: units))
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                        }
                        .frame(minHeight: 48)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { editing = weighIn }
                        Button("Delete", systemImage: "trash", role: .destructive) { remove(weighIn) }
                    }
                    .accessibilityHint("Edits this weigh-in")
                    .accessibilityIdentifier("weighIn-\(weighIn.dayKey)")
                    .transition(.nfArrive)
                }
                if all.count > 5 {
                    RowDivider()
                    Button(showsAllEntries ? "Show less" : "Show all \(all.count)") {
                        withAnimation(.nfExpand) { showsAllEntries.toggle() }
                    }
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .animation(.nfBase, value: store.weighIns)
        }
    }

    private func remove(_ weighIn: WeighIn) {
        errorMessage = nil
        Task {
            do {
                try await store.deleteWeight(on: weighIn.dayKey)
                Toaster.shared.show("Weigh-in deleted", systemImage: "trash")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    private func value(_ kg: Double) -> Double { units == .us ? kg * WeightUnit.poundsPerKilogram : kg }

    @ViewBuilder
    private var chart: some View {
        if shown.count >= 2 {
            Chart {
                ForEach(shown) { weighIn in
                    LineMark(x: .value("Day", weighIn.dayKey.startDate()), y: .value("Weight", value(weighIn.kg)))
                        .foregroundStyle(Flow.fuel.solid)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Day", weighIn.dayKey.startDate()), y: .value("Weight", value(weighIn.kg)))
                        .foregroundStyle(Flow.fuel.solid)
                        .symbolSize(20)
                }
                if let picked {
                    RuleMark(x: .value("Day", picked.dayKey.startDate()))
                        .foregroundStyle(Color.border)
                        .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                            VStack(spacing: 2) {
                                Text(WeightUnit.display(picked.kg, system: units)).nfFont(.label).foregroundStyle(.ink)
                                Text(picked.dayKey.startDate().formatted(.dateTime.month(.abbreviated).day()))
                                    .nfFont(.caption)
                                    .foregroundStyle(.inkMuted)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control, style: .continuous))
                        }
                }
                if let goal = user.body.goalKg {
                    RuleMark(y: .value("Goal", value(goal)))
                        .foregroundStyle(Flow.train.solid)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Goal").nfFont(.caption).foregroundStyle(Flow.train.text)
                        }
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) }
            .chartXSelection(value: $touched)
            .sensoryFeedback(.selection, trigger: picked) { _, new in new != nil }
            .frame(height: 200)
            .accessibilityLabel("Weight over \(range.rawValue)")
            .accessibilityIdentifier("weightChart")
        } else {
            Text(shown.isEmpty ? "No weigh-ins in this time yet." : "One more weigh-in and the line starts.")
                .nfFont(.body)
                .foregroundStyle(.inkMuted)
                .frame(maxWidth: .infinity, minHeight: 120)
        }
    }

    private var stats: some View {
        let first = shown.first?.kg
        let last = shown.last?.kg
        var changeText = "–"
        if let first, let last { changeText = change(from: first, to: last) }
        return HStack(spacing: 0) {
            stat("Start", first.map { WeightUnit.display($0, system: units) } ?? "–")
            stat("Now", last.map { WeightUnit.display($0, system: units) } ?? "–")
            stat("Change", changeText)
            stat("Goal", user.body.goalKg.map { WeightUnit.display($0, system: units) } ?? "Not set")
        }
    }

    private var advicePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(plan.headline)
                .nfFont(.headline)
                .foregroundStyle(plan.status == .offTrack ? Flow.train.text : Flow.fuel.text)
                .accessibilityIdentifier("weightHeadline")
            ForEach(plan.advice, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Circle().fill(Flow.fuel.solid).frame(width: 6, height: 6)
                    Text(line)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let energy = store.energy {
                Text(energy.line)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("energyLine")
                if energy.isReady, let suggestion = energy.suggestion, suggestion.differs {
                    Button("Use \(suggestion.calories.formatted()) kcal a day") { useTarget(suggestion.calories) }
                        .buttonStyle(OutlineButtonStyle())
                        .accessibilityIdentifier("useEnergyTarget")
                } else if !energy.isReady {
                    progress("Weigh-ins", energy.progress.weighIns, energy.progress.needs.weighIns)
                    progress("Days of food logged", energy.progress.foodDays, energy.progress.needs.foodDays)
                }
            }
        }
        .panel()
    }

    /// Between the two weights as they're shown, so the sum always adds up.
    private func change(from first: Double, to last: Double) -> String {
        let shownValue = WeightUnit.typed(fromKilograms: last, system: units) - WeightUnit.typed(fromKilograms: first, system: units)
        let sign = shownValue > 0.05 ? "+" : shownValue < -0.05 ? "−" : ""
        return "\(sign)\(abs(shownValue).fieldText) \(units == .us ? "lb" : "kg")"
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).nfFont(.label).foregroundStyle(.ink).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).nfFont(.caption).foregroundStyle(.inkMuted)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var goal: some View {
        VStack(alignment: .leading, spacing: Space.group) {
            Text("Goal weight")
                .nfFont(.headline)
                .foregroundStyle(.ink)
            HStack(alignment: .bottom, spacing: 10) {
                NumberField(label: "Goal", unit: units == .us ? "lb" : "kg", text: $goalText, identifier: "goalWeight")
                Button("Save", action: saveGoal)
                    .buttonStyle(OutlineButtonStyle())
                    .frame(width: 96)
                    .accessibilityIdentifier("saveGoalWeight")
            }
            Text("Optional. Shows when you’d reach it.")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
        }
        .panel()
    }

    private func progress(_ label: String, _ value: Int, _ needed: Int) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).nfFont(.caption).foregroundStyle(.inkMuted)
                Spacer()
                Text("\(min(value, needed)) of \(needed)").nfFont(.caption).foregroundStyle(.ink).monospacedDigit()
            }
            FillBar(fraction: Double(min(value, needed)) / Double(max(needed, 1)), color: Flow.fuel.solid, track: Color.ink.opacity(0.08), height: 6)
        }
        .accessibilityElement(children: .combine)
    }

    private func saveGoal() {
        errorMessage = nil
        var body = user.body
        if goalText.trimmingCharacters(in: .whitespaces).isEmpty {
            body.goalKg = nil
        } else if let typed = goalText.number, (25...350).contains(WeightUnit.kilograms(from: typed, system: units)) {
            body.goalKg = WeightUnit.kilograms(from: typed, system: units)
        } else {
            errorMessage = "That goal doesn’t look right. Check it, or leave it empty."
            return
        }
        Task {
            do {
                try await session.updateBody(body)
                Toaster.shared.show("Goal weight saved")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    private func useTarget(_ calories: Int) {
        var goals = user.goals
        goals.dailyCalories = calories
        Task {
            do {
                try await store.updateGoals(goals)
                await store.loadWeight()
                Toaster.shared.show("Calorie target updated")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}
