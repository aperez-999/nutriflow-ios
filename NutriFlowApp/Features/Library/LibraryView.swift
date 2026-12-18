import SwiftUI

/// Train: write or say a workout (or track one live), the week at a glance, the muscles worked,
/// the notebook of past sessions, and plans and exercises one tap further.
struct LibraryView: View {

    static let askTraining = "Plan my training week"
    static let askMeals = "Plan my meals for the week"

    @Environment(LibraryStore.self) private var store
    @Environment(TodayStore.self) private var today
    @Environment(SessionStore.self) private var session
    @State private var editingWorkout: Workout?
    @State private var logging: Logging?
    /// A live session left open, kept on the phone.
    @State private var unfinished = SessionDraft.load()

    /// A session sheet to show, as an item so each opening starts fresh.
    struct Logging: Identifiable {
        let id = UUID()
        let draft: SessionDraft
    }
    @State private var notebook: Page?

    /// A notebook page to open: blank, listening, or a saved workout.
    struct Page: Identifiable {
        let id = UUID()
        var editing: Workout?
        var listens = false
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
                        NotebookBar(unfinished: unfinished?.isLive == true ? unfinished : nil,
                                    onWrite: { notebook = Page() },
                                    onSay: { notebook = Page(listens: true) },
                                    onLive: { logging = Logging(draft: $0) })
                        hero
                        let past = today.workouts.filter { DayKey($0.date) <= DayKey(.now) }
                        if !past.isEmpty {
                            ThisWeek(workouts: past)
                        }
                        weekMuscles
                        TrainingHistory(workouts: past, onEdit: edit, onDelete: deleteWorkout)
                        more
                    }
                }
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
            }
            .themedBackground()
            .refreshable { await store.load() }
            .sheet(item: $notebook) { page in
                if let workout = page.editing {
                    NotebookSheet(editing: workout)
                } else {
                    NotebookSheet(listens: page.listens)
                }
            }
            .sheet(item: $logging, onDismiss: { unfinished = SessionDraft.load() }) { logging in
                WorkoutSessionSheet(draft: logging.draft)
            }
            .sheet(item: $editingWorkout) { workout in
                EditWorkoutSheet(workout: workout, kg: today.latestKg ?? session.session?.user.body.weightKg) { try await today.update(workout, with: $0); Toaster.shared.show("Workout updated") }
            }
            .navigationDestination(for: String.self) { id in
                PlanDetailView(planID: id)
            }
            .navigationDestination(for: More.self) { screen($0) }
            .navigationDestination(for: LibraryExercise.self) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
    }

    /// A session written set by set opens as its notebook page; a quick log opens its short form.
    private func edit(_ workout: Workout) {
        if (workout.exercises ?? []).isEmpty {
            editingWorkout = workout
        } else {
            notebook = Page(editing: workout)
        }
    }

    /// The screens behind "More".
    enum More: Hashable { case plans, exercises }

    @ViewBuilder private func screen(_ more: More) -> some View {
        switch more {
        case .plans:
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    plans(.training)
                    plans(.meal)
                }
                .screenPadding()
            }
            .themedBackground()
            .navigationTitle("Plans")
        case .exercises:
            ScrollView { ExerciseList(library: store.exercises).screenPadding() }
                .themedBackground()
                .navigationTitle("Exercises")
        }
    }

    /// Plans and the exercise library, a tap away instead of on the page.
    private var more: some View {
        SettingsSection(title: "More") {
            NavigationLink(value: More.plans) {
                MoreRow(title: "Plans from your coach", systemImage: "calendar",
                        detail: store.plans.isEmpty ? "A week of training or meals, built for you" : "\(store.plans.count) saved")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("plans")
            RowDivider()
            NavigationLink(value: More.exercises) {
                MoreRow(title: "Exercises", systemImage: "figure.strengthtraining.traditional",
                        detail: store.exercises.map { "\($0.exercises.count) with form cues and the muscles they work" } ?? "How to do each one")
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("exercises")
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
            AskRow(title: kind == .training ? "No training plan yet" : "No meal plan yet",
                   action: kind == .training ? "Plan my week" : "Plan my meals",
                   flow: kind == .training ? .train : .fuel) {
                onAsk(kind == .training ? Self.askTraining : Self.askMeals)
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

/// A row that opens another screen.
private struct MoreRow: View {
    let title: String
    let systemImage: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.ink)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).nfFont(.headline).foregroundStyle(.ink)
                Text(detail).nfFont(.caption).foregroundStyle(.inkMuted)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.inkMuted)
        }
        .padding(.vertical, 14)
        .contentShape(.rect)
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

/// Past sessions as notebook pages: the name and day, then a plain line for each exercise.
private struct TrainingHistory: View {
    let workouts: [Workout]
    let onEdit: (Workout) -> Void
    let onDelete: (Workout) -> Void
    @State private var showsAll = false

    var body: some View {
        let recent = workouts.sorted { $0.date > $1.date }
        let shown = Array(recent.prefix(showsAll ? 12 : 4))
        if !recent.isEmpty {
            SettingsSection(title: "Notebook") {
                ForEach(shown) { workout in
                    if workout.id != shown.first?.id { RowDivider() }
                    Button { onEdit(workout) } label: { NotebookPage(workout: workout) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button("Edit", systemImage: "pencil") { onEdit(workout) }
                            Button("Delete", systemImage: "trash", role: .destructive) { onDelete(workout) }
                        }
                        .accessibilityHint("Opens the workout")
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
            .accessibilityIdentifier("notebookPages")
        }
    }
}

/// One session as it would be written down. A quick log keeps its one line of detail.
private struct NotebookPage: View {
    let workout: Workout
    private var us: Bool { UnitSystem.current == .us }

    var body: some View {
        let exercises = workout.exercises ?? []
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(workout.title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(workout.date.formatted(.dateTime.weekday(.abbreviated).day()))
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            if exercises.isEmpty {
                Text([workout.detail(), "\(Int(workout.caloriesBurned)) kcal"].compactMap { $0 }.joined(separator: ", "))
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            } else {
                ForEach(Array(exercises.prefix(3).enumerated()), id: \.offset) { _, exercise in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(exercise.name)
                            .lineLimit(1)
                        Spacer(minLength: 8)
                        Text(Notebook.setsText(exercise.sets, us: us))
                            .lineLimit(1)
                    }
                    .nfFont(.caption)
                    .foregroundStyle(.ink)
                }
                Text([exercises.count > 3 ? "\(exercises.count - 3) more" : nil, "\(Int(workout.duration)) min",
                      "\(Int(workout.caloriesBurned)) kcal"].compactMap { $0 }.joined(separator: ", "))
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
        .padding(.vertical, 14)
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
        let twoWeeksAgo = Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now
        let split = SplitProgram(days: workouts.filter { $0.date >= twoWeeksAgo }.sorted { $0.date > $1.date }.compactMap(SplitDay.init))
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
            if let split {
                Text("Training \(split.rawValue)")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("splitProgram")
            }
        }
        .panel()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("thisWeek")
    }

    /// "45 min", "3 h 10 min".
    private static func time(_ minutes: Int) -> String {
        minutes < 60 ? "\(minutes) min" : minutes % 60 == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(minutes % 60) min"
    }
}
