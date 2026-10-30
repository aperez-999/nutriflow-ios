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
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Library")
                            .font(.nfDisplay)
                            .foregroundStyle(.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(subtitle)
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                    }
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

    private var subtitle: String {
        let training = store.plans(of: .training).count
        let meals = store.plans(of: .meal).count
        let exercises = store.exercises?.exercises.count ?? 0
        return "\(training) training plan\(training == 1 ? "" : "s"), \(meals) meal plan\(meals == 1 ? "" : "s"), \(exercises) exercises."
    }

    @ViewBuilder
    private func plans(_ kind: SavedPlan.Kind) -> some View {
        let plans = store.plans(of: kind)
        if plans.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(kind == .training ? "No training plans yet." : "No meal plans yet.")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Text(kind == .training
                     ? "Ask your coach to plan your training week. It lands here, ready to log one session at a time."
                     : "Ask your coach for a meal plan. It lands here, and each meal logs in one tap.")
                    .font(.nfBody)
                    .foregroundStyle(.inkMuted)
            }
            .panel()
        } else {
            VStack(spacing: 12) {
                ForEach(plans) { plan in
                    NavigationLink(value: plan.id) { PlanCard(plan: plan) }
                        .buttonStyle(PressableStyle())
                }
            }
        }
    }
}

/// A saved plan on the shelf: its name, when it was made, and one segment per session or meal.
private struct PlanCard: View {
    let plan: SavedPlan

    var body: some View {
        let flow: Flow = plan.kind == .training ? .train : .fuel
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(plan.title)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            HStack(spacing: 4) {
                ForEach(plan.items.indices, id: \.self) { index in
                    Capsule()
                        .fill(plan.items[index].isCompleted ? flow.solid : Color.ink.opacity(0.1))
                        .frame(height: 6)
                }
            }
            Text("\(plan.completedCount) of \(plan.items.count) logged, made \(plan.generatedAt.formatted(.dateTime.month(.abbreviated).day()))")
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
        }
        .panel()
        .accessibilityElement(children: .combine)
    }
}
