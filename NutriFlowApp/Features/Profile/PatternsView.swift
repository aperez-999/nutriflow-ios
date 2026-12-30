import SwiftUI

/// Looking back: last week against the one before, what your logs show, each with the days it's
/// from, and two weeks to try one change.
struct PatternsView: View {
    @Environment(TodayStore.self) private var today
    let user: User
    let weekReview: WeekReview

    @AppStorage(Experiment.storageKey) private var stored = ""

    private var targets: FuelTargets { FuelTargets(goals: user.goals) }
    private var days: [DayFacts] {
        DayFacts.days(meals: today.meals, workouts: today.workouts, checkIns: today.checkIns, today: today.today)
    }
    private var experiment: Experiment? { Experiment(stored: stored) }

    var body: some View {
        let days = days
        let patterns = Pattern.find(in: days, targets: targets)
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                if let experiment {
                    trying(experiment, days: days)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Last week, \(weekReview.period)")
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                        .padding(.leading, 4)
                        .accessibilityAddTraits(.isHeader)
                    WeekReviewDetail(review: weekReview)
                }
                .accessibilityIdentifier("lastWeek")

                SettingsSection(title: "What your logs show") {
                    if patterns.isEmpty {
                        Text(days.count < 14
                             ? "\(days.count) \(days.count == 1 ? "day" : "days") logged so far. Patterns show up after a few weeks."
                             : "Nothing stands out yet. Your days look much alike.")
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 14)
                            .accessibilityIdentifier("noPatterns")
                    }
                    ForEach(patterns) { pattern in
                        if pattern != patterns.first { RowDivider() }
                        row(pattern)
                    }
                }
            }
            .screenPadding()
            .animation(.nfBase, value: stored)
        }
        .themedBackground()
        .navigationTitle("Week and patterns")
    }

    private func row(_ pattern: Pattern) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(pattern.headline)
                .nfFont(.headline)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(pattern.detail)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
            if experiment == nil {
                Button("Try \(pattern.id.title.prefix(1).lowercased() + pattern.id.title.dropFirst()) for two weeks") {
                    stored = Experiment(kind: pattern.id, start: today.today).stored
                }
                .nfFont(.label)
                .foregroundStyle(Flow.fuel.text)
                .frame(minHeight: 44)
                .accessibilityIdentifier("try-\(pattern.id.rawValue)")
            }
        }
        .padding(.vertical, 14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pattern-\(pattern.id.rawValue)")
    }

    private func trying(_ experiment: Experiment, days: [DayFacts]) -> some View {
        let now = today.today
        let over = experiment.isOver(today: now)
        let result = experiment.summary(days: days, targets: targets, today: now)
        let day = min(experiment.dayNumber(today: now), Experiment.length)
        return SettingsSection(title: over ? "Two weeks, done" : "Two weeks") {
            VStack(alignment: .leading, spacing: 10) {
                Text(experiment.kind.title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                if !over {
                    Text("Day \(day) of \(Experiment.length)")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    HStack(spacing: 4) {
                        ForEach(1...Experiment.length, id: \.self) { index in
                            Capsule()
                                .fill(index <= day ? Flow.fuel.text : Color.border)
                                .frame(height: 4)
                        }
                    }
                    .accessibilityHidden(true)
                }
                Text(result.counted == 0 ? "Nothing to count yet. Today counts once it’s over."
                                         : "Kept \(result.kept) of \(result.counted) \(result.counted == 1 ? "day" : "days")\(over ? "" : " so far")")
                    .nfFont(.body)
                    .foregroundStyle(.ink)
                if let outcome = result.outcome {
                    Text(outcome)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if over {
                    Text("Two weeks is a small sample, so read it as a hint.")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                Button(over ? "Done" : "Stop") { stored = "" }
                    .nfFont(.label)
                    .foregroundStyle(.tint)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("endExperiment")
            }
            .padding(.vertical, 14)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("experiment")
        }
    }
}
