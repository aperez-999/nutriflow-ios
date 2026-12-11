import SwiftUI

/// Train: start a workout (or pick one back up), then what's next from the coach's plans, the
/// sessions you've logged, the plans themselves and the exercise library.
struct LibraryView: View {
    enum Section: String, CaseIterable, Identifiable {
        case training = "Training"
        case meals = "Meals"
        case exercises = "Exercises"
        var id: String { rawValue }
    }

    static let askTraining = "Plan my training week"
    static let askMeals = "Plan my meals for the week"

    @Environment(LibraryStore.self) private var store
    @Environment(TodayStore.self) private var today
    @Environment(SessionStore.self) private var session
    @State private var section = Section.training
    @State private var editingWorkout: Workout?
    @State private var logging: Logging?
    /// A live session left open, kept on the phone.
    @State private var unfinished = SessionDraft.load()

    /// A session sheet to show, as an item so each opening starts fresh.
    struct Logging: Identifiable {
        let id = UUID()
        let draft: SessionDraft
    }
    /// Sends a question to the coach and opens Coach.
    let onAsk: (String) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    Text("Train")
                        .nfFont(.display)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)

                    switch store.phase {
                    case .failed(let message) where store.plans.isEmpty && store.exercises == nil:
                        ErrorNote(message: message)
                        Button("Try again") { Task { await store.load() } }
                            .buttonStyle(InkButtonStyle())
                    default:
                        StartWorkout(unfinished: unfinished?.isLive == true ? unfinished : nil) { draft in
                            logging = Logging(draft: draft)
                        }
                        hero
                        VStack(alignment: .leading, spacing: 24) {
                            ChoiceBar(label: "Show", options: Section.allCases, selection: $section)
                            Group {
                                switch section {
                                case .training:
                                    VStack(alignment: .leading, spacing: Space.section) {
                                        TrainingHistory(workouts: today.workouts, onEdit: edit,
                                                        onDelete: deleteWorkout)
                                        weekMuscles
                                        plans(.training)
                                    }
                                case .meals: plans(.meal)
                                case .exercises: ExerciseList(library: store.exercises)
                                }
                            }
                            .id(section)
                            .transition(.nfArrive)
                        }
                    }
                }
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .animation(.nfBase, value: section)
            }
            .themedBackground()
            .refreshable { await store.load() }
            .sheet(item: $logging, onDismiss: { unfinished = SessionDraft.load() }) { logging in
                WorkoutSessionSheet(draft: logging.draft)
            }
            .sheet(item: $editingWorkout) { workout in
                EditWorkoutSheet(workout: workout, kg: today.latestKg ?? session.session?.user.body.weightKg) { try await today.update(workout, with: $0); Toaster.shared.show("Workout updated") }
            }
            .navigationDestination(for: String.self) { id in
                PlanDetailView(planID: id)
            }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
    }

    /// A session logged set by set opens as one; a quick log opens its short form.
    private func edit(_ workout: Workout) {
        if (workout.exercises ?? []).isEmpty {
            editingWorkout = workout
        } else {
            logging = Logging(draft: SessionDraft(editing: workout, history: today.workouts))
        }
    }

    /// Deletes a past workout; it comes back if the server refuses, and a toast says so.
    private func deleteWorkout(_ workout: Workout) {
        Task {
            do {
                try await today.delete(workout)
                Toaster.shared.show("Workout deleted", systemImage: "trash")
            } catch {
                Toaster.shared.show("Couldn’t delete. Try again.", systemImage: "exclamationmark.circle.fill")
            }
        }
    }

    /// The next session still to log from the newest training plan; without any plan, what
    /// the Library is for and a way to start one.
    @ViewBuilder
    private var hero: some View {
        if let plan = store.plans(of: .training).first(where: { $0.completedCount < $0.items.count }),
           let next = plan.items.first(where: { !$0.isCompleted }) {
            NavigationLink(value: plan.id) {
                UpNextCard(plan: plan, session: next)
            }
            .buttonStyle(PressableStyle())
            .accessibilityIdentifier("upNext")
        } else if store.plans.isEmpty {
            EmptyLibraryCard(onTraining: { onAsk(Self.askTraining) }, onMeals: { onAsk(Self.askMeals) })
        }
    }

    /// The muscles worked by the last seven days' workouts, matched to the exercise library.
    @ViewBuilder
    private var weekMuscles: some View {
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let names = today.workouts.filter { $0.date >= weekAgo && DayKey($0.date) <= DayKey(.now) }.compactMap(\.workoutName)
        if let library = store.exercises, case let load = library.muscleLoad(for: names), !load.levels.isEmpty {
            TargetMusclesPanel(title: "Muscles this week", detail: nil,
                               levels: load.levels, counts: load.exercises, countNoun: "session")
        }
    }

    @ViewBuilder
    private func plans(_ kind: SavedPlan.Kind) -> some View {
        let plans = store.plans(of: kind)
        if plans.isEmpty {
            // With no plans at all, the card at the top already offers this.
            if !store.plans.isEmpty || kind == .meal {
                AskRow(title: kind == .training ? "No training plan yet" : "No meal plan yet",
                       action: kind == .training ? "Plan my week" : "Plan my meals",
                       flow: kind == .training ? .train : .fuel) {
                    onAsk(kind == .training ? Self.askTraining : Self.askMeals)
                }
            }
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

/// The next session of the current plan, as the first thing on the page.
private struct UpNextCard: View {
    let plan: SavedPlan
    let session: PlanItem

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Up next")
                    .nfFont(.caption)
                    .foregroundStyle(Flow.train.text)
                Spacer()
                Text("\(plan.completedCount + 1) of \(plan.items.count)")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(session.title)
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .multilineTextAlignment(.leading)
                Text("\(session.minutes) min, \(session.intensity.rawValue), \(plan.title)")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(2)
            }
            // The plan as dots: done, next, still to come.
            HStack(spacing: 6) {
                ForEach(Array(plan.items.enumerated()), id: \.offset) { index, item in
                    Capsule()
                        .fill(item.isCompleted ? Flow.train.solid : index == plan.completedCount ? Flow.train.solid.opacity(0.45) : Color.ink.opacity(0.08))
                        .frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(Space.inset)
        .background {
            RoundedRectangle(cornerRadius: Radius.panel)
                .fill(.themeSurface)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the plan")
    }
}

/// No plans yet: what lives here, and one tap to ask the coach for either kind.
private struct EmptyLibraryCard: View {
    let onTraining: () -> Void
    let onMeals: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Plans from your coach")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                Text("A week of training or meals, built around your goals. Each one logs in a tap.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                Button("Plan training", action: onTraining)
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("askTrainingPlan")
                Button("Plan meals", action: onMeals)
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("askMealPlan")
            }
        }
        .padding(Space.inset)
        .background {
            RoundedRectangle(cornerRadius: Radius.panel)
                .fill(.themeSurface)
        }
    }
}

/// One line and a link, for a section with nothing in it yet.
private struct AskRow: View {
    let title: String
    let action: String
    let flow: Flow
    let onTap: () -> Void

    var body: some View {
        HStack {
            Text(title)
                .nfFont(.body)
                .foregroundStyle(.inkMuted)
            Spacer()
            Button(action: onTap) {
                Label(action, systemImage: "plus")
                    .nfFont(.label)
                    .foregroundStyle(flow.text)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 4)
    }
}

/// The split you've been training (read from the last two weeks' workout names) and the
/// recent sessions, each with its day of the split.
private struct TrainingHistory: View {
    let workouts: [Workout]
    let onEdit: (Workout) -> Void
    let onDelete: (Workout) -> Void
    @State private var showsAll = false

    var body: some View {
        let twoWeeksAgo = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        let recent = workouts.filter { DayKey($0.date) <= DayKey(.now) }.sorted { $0.date > $1.date }
        let program = SplitProgram(days: recent.filter { $0.date >= twoWeeksAgo }.compactMap(SplitDay.init))
        let shown = Array(recent.prefix(showsAll ? 12 : 4))
        if !recent.isEmpty {
            SettingsSection(title: "Your training") {
                ThisWeek(workouts: recent)
                    .padding(.vertical, 14)
                RowDivider()
                if let program {
                    HStack {
                        Text("Split")
                            .nfFont(.label)
                            .foregroundStyle(.inkMuted)
                        Spacer()
                        Text(program.rawValue)
                            .nfFont(.headline)
                            .foregroundStyle(Flow.train.text)
                            .accessibilityIdentifier("splitProgram")
                    }
                    .padding(.vertical, 14)
                    RowDivider()
                }
                ForEach(shown) { workout in
                    if workout.id != shown.first?.id { RowDivider() }
                    Button { onEdit(workout) } label: { historyRow(workout) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { onEdit(workout) }
                            Button("Delete", systemImage: "trash", role: .destructive) { onDelete(workout) }
                        }
                        .accessibilityHint("Edits the workout")
                        .transition(.nfArrive)
                }
                if recent.count > 4 {
                    RowDivider()
                    Button(showsAll ? "Show less" : "Show more") {
                        withAnimation(.nfExpand) { showsAll.toggle() }
                    }
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
        }
    }

    private func historyRow(_ workout: Workout) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(workout.title)
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text(([workout.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()), workout.detail()]
                      + [(workout.exercises ?? []).isEmpty ? nil : "\(workout.exercises!.count) \(workout.exercises!.count == 1 ? "exercise" : "exercises")", "\(Int(workout.caloriesBurned)) kcal"]
                        .compactMap { $0 }).joined(separator: ", "))
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            Spacer(minLength: 8)
            if let day = SplitDay(workout) {
                Text(day.rawValue)
                    .nfFont(.caption)
                    .foregroundStyle(Flow.train.text)
                    .fixedSize()
            }
        }
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
                    Text("\(plan.completedCount) of \(plan.items.count) logged, \(plan.generatedAt.formatted(.dateTime.month(.abbreviated).day()))")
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

/// This week at a glance: a dot for each day trained, what each session was, and the totals.
private struct ThisWeek: View {
    let workouts: [Workout]
    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday.rawValue

    var body: some View {
        let start = (WeekStart(rawValue: weekStart) ?? .monday).start(of: DayKey(.now))
        let days = (0..<7).map { start.adding(days: $0) }
        let week = workouts.filter { DayKey($0.date) >= start && DayKey($0.date) <= DayKey(.now) }.sorted { $0.date < $1.date }
        let trained = Set(week.map { DayKey($0.date) })
        let minutes = Int(week.reduce(0) { $0 + $1.duration })
        let names = week.map { SplitDay($0)?.rawValue ?? $0.activity ?? $0.title }
        let initials = (WeekStart(rawValue: weekStart) ?? .monday).initials

        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("This week")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                Spacer()
                Text(week.isEmpty ? "Nothing yet" : "\(week.count) \(week.count == 1 ? "session" : "sessions"), \(Self.time(minutes))")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .monospacedDigit()
            }
            HStack(spacing: 0) {
                ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                    VStack(spacing: 6) {
                        Circle()
                            .fill(trained.contains(day) ? Flow.train.solid : Color.border)
                            .frame(width: 10, height: 10)
                        Text(initials[index])
                            .nfFont(.caption)
                            .foregroundStyle(day == DayKey(.now) ? .ink : .inkMuted)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            if !names.isEmpty {
                Text(names.joined(separator: ", "))
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("thisWeek")
    }

    /// "45 min", "3 h 10 min".
    private static func time(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
