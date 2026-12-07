import SwiftUI

/// Library: the plans the coach built (saved on the account), and the exercise library.
struct LibraryView: View {
    enum Section: String, CaseIterable, Identifiable {
        case training = "Training"
        case meals = "Meals"
        case exercises = "Exercises"
        var id: String { rawValue }
    }

    @Environment(LibraryStore.self) private var store
    @Environment(TodayStore.self) private var today
    @State private var section = Section.training

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    Text("Library")
                        .nfFont(.display)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    ChoiceBar(label: "Show", options: Section.allCases, selection: $section)

                    switch store.phase {
                    case .failed(let message) where store.plans.isEmpty && store.exercises == nil:
                        ErrorNote(message: message)
                        Button("Try again") { Task { await store.load() } }
                            .buttonStyle(InkButtonStyle())
                    default:
                        Group {
                            switch section {
                            case .training:
                                weekMuscles
                                plans(.training)
                            case .meals: plans(.meal)
                            case .exercises: ExerciseList(library: store.exercises)
                            }
                        }
                        .id(section)
                        .transition(.nfArrive)
                    }
                }
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .animation(.nfBase, value: section)
            }
            .background(.canvas)
            .refreshable { await store.load() }
            .navigationDestination(for: String.self) { id in
                PlanDetailView(planID: id)
            }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
    }

    /// The muscles worked by the last seven days' workouts, matched to the exercise library.
    @ViewBuilder
    private var weekMuscles: some View {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let names = today.workouts.filter { $0.date >= weekAgo && $0.date <= .now }.compactMap(\.workoutName)
        if let library = store.exercises, case let load = library.muscleLoad(for: names), !load.levels.isEmpty {
            TargetMusclesPanel(title: "Your week", detail: "Muscles your last 7 days of workouts trained",
                               levels: load.levels, counts: load.exercises, countNoun: "session")
        }
    }

    @ViewBuilder
    private func plans(_ kind: SavedPlan.Kind) -> some View {
        let plans = store.plans(of: kind)
        if plans.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(kind == .training ? "No training plans yet" : "No meal plans yet")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text(kind == .training
                     ? "Ask your coach to plan your week. It lands here, ready to log one session at a time."
                     : "Ask your coach for a meal plan. It lands here, and each meal logs in one tap.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
            }
            .padding(.horizontal, 4)
        } else {
            SettingsSection(title: kind == .training ? "Training plans" : "Meal plans") {
                ForEach(Array(plans.enumerated()), id: \.element.id) { index, plan in
                    if index > 0 { RowDivider() }
                    NavigationLink(value: plan.id) { PlanRow(plan: plan) }
                        .buttonStyle(.plain)
                }
            }
        }
    }
}

/// A saved plan in the list: its name, how much of it is logged, and a thin bar for it.
private struct PlanRow: View {
    let plan: SavedPlan

    var body: some View {
        let flow: Flow = plan.kind == .training ? .train : .fuel
        let done = plan.items.isEmpty ? 0 : Double(plan.completedCount) / Double(plan.items.count)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.title)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text("\(plan.completedCount) of \(plan.items.count) logged · \(plan.generatedAt.formatted(.dateTime.month(.abbreviated).day()))")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            FillBar(fraction: done, color: flow.solid, track: Color.ink.opacity(0.06), height: 4)
        }
        .padding(.vertical, 16)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
