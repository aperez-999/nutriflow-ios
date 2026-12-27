import SwiftUI

/// Today's session, opened from its card: what it is, the exercises it holds (last time's, with
/// the weights used), and a start. When the day goes another way, a tap sets a different kind of
/// session, or rest, for today only.
struct PlanSheet: View {
    @Environment(TodayStore.self) private var today
    @Environment(LibraryStore.self) private var library
    let plan: DayPlan
    /// The kinds of session to offer, the split's days first.
    let options: [SplitDay]
    let onChoose: (PlanChoice) -> Void
    let onStart: ([WorkoutPlanner.Suggestion]) -> Void
    let onCheckIn: () -> Void

    var body: some View {
        let exercises = suggestions
        SheetScaffold(title: "Today", detail: nil) {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(plan.session)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("planSheetSession")
                    Text(plan.detail)
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Change check-in", action: onCheckIn)
                        .nfFont(.label)
                        .foregroundStyle(.tint)
                        .frame(minHeight: 36)
                        .accessibilityIdentifier("planCheckIn")
                }

                if plan.focus != nil && plan.focus != .cardio {
                    exerciseList(exercises)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Training something else?")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                    FlowLayout(spacing: 8) {
                        ForEach(options, id: \.self) { day in
                            chip(day.planTitle, isOn: plan.focus == day, id: "plan-\(day.rawValue)") { onChoose(.day(day)) }
                        }
                        chip("Rest", isOn: plan.isRest, id: "plan-rest") { onChoose(.rest) }
                    }
                }
            }
            .animation(.nfBase, value: plan)
        } action: {
            if plan.isRest || plan.focus == nil {
                Button("Log a walk or stretch") { onStart([]) }
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("startPlan")
            } else {
                Button("Start \(plan.focus?.planTitle.lowercased() ?? "session")") { onStart(exercises) }
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("startPlan")
            }
        }
    }

    /// Last time's exercises for this kind of day, and one or two new ones.
    private var suggestions: [WorkoutPlanner.Suggestion] {
        guard let focus = plan.focus, focus != .cardio else { return [] }
        return WorkoutPlanner.plan(named: focus.planTitle, history: today.workouts,
                                   library: library.exercises?.exercises ?? [])
    }

    @ViewBuilder
    private func exerciseList(_ exercises: [WorkoutPlanner.Suggestion]) -> some View {
        if exercises.isEmpty {
            Text("Nothing logged for this kind of day yet. Start it and add what you do.")
                .nfFont(.body)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(exercises.prefix(7).enumerated()), id: \.element.id) { index, suggestion in
                    if index > 0 { RowDivider() }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(suggestion.exercise.name)
                            .nfFont(.body)
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 8)
                        Text(suggestion.isNew ? "New" : WeightUnit.summary(suggestion.exercise.sets) ?? "")
                            .nfFont(.label)
                            .foregroundStyle(suggestion.isNew ? Flow.train.text : .inkMuted)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
            .rowGroup()
            .accessibilityIdentifier("planExercises")
        }
    }

    private func chip(_ title: String, isOn: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .nfFont(.label)
                .foregroundStyle(isOn ? Flow.train.text : .ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 40)
                .background(isOn ? AnyShapeStyle(Flow.train.subtle) : AnyShapeStyle(.themeSurface), in: .capsule)
                .overlay(Capsule().strokeBorder(isOn ? Flow.train.solid.opacity(0.4) : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? [.isSelected, .isButton] : .isButton)
        .accessibilityIdentifier(id)
        .sensoryFeedback(.selection, trigger: isOn)
    }
}
