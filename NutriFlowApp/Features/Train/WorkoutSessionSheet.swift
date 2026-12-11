import SwiftUI

/// Logging a workout exercise by exercise: during it, ticking off sets with a rest timer, or
/// afterwards. Naming it ("Push day") brings back the last one like it with its weights, plus
/// something new now and then. Finishing shows the calories, where they came from, and what
/// went up since last time.
struct WorkoutSessionSheet: View {
    @Environment(TodayStore.self) private var today
    @Environment(LibraryStore.self) private var library
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var draft: SessionDraft
    @State private var isPicking = false
    @State private var restEnds: Date?
    @State private var review: Review?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    /// Rest between sets, in seconds.
    static let rest: TimeInterval = 90

    private enum Field: Hashable { case name }

    init(draft: SessionDraft) {
        _draft = State(initialValue: draft)
    }

    private var us: Bool { UnitSystem.current == .us }
    private var catalog: [LibraryExercise] { library.exercises?.exercises ?? [] }
    private var kg: Double? { today.latestKg ?? session.session?.user.body.weightKg }

    var body: some View {
        NavigationStack {
            Group {
                if let review {
                    ReviewView(draft: draft, review: review, history: today.workouts, isSaving: isSaving,
                               errorMessage: errorMessage, onCalories: { self.review?.set(manual: $0) },
                               onBack: { withAnimation(.nfBase) { self.review = nil } }, onSave: save)
                        .transition(.nfArrive)
                } else {
                    editor
                }
            }
            .themedBackground()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if draft.isLive && review == nil {
                        Button("Discard", role: .destructive, action: discard)
                            .tint(.inkMuted)
                            .accessibilityIdentifier("discardWorkout")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.ink)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { focus = nil }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $isPicking) {
                ExercisePicker(catalog: catalog) { add($0) }
            }
        }
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(draft.isLive && !draft.exercises.isEmpty)
        .onChange(of: draft) { _, draft in
            // A live session is kept on the phone until it's saved or discarded.
            if draft.isLive { draft.store() }
        }
    }

    // MARK: Editing

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if draft.exercises.isEmpty {
                    starters
                }
                ForEach($draft.exercises) { $exercise in
                    ExerciseCard(exercise: $exercise, isLive: draft.isLive, us: us,
                                 onDone: { restEnds = .now.addingTimeInterval(Self.rest) },
                                 onRemove: { remove(exercise) })
                }
                Button {
                    isPicking = true
                } label: {
                    Label("Add exercise", systemImage: "plus")
                }
                .buttonStyle(OutlineButtonStyle())
                .accessibilityIdentifier("addExercise")
            }
            .padding(.horizontal, Space.page)
            .padding(.bottom, 24)
            .animation(.nfBase, value: draft.exercises.map(\.id))
        }
        .scrollDismissesKeyboard(.interactively)
        .pinnedBottomBar {
            VStack(spacing: 10) {
                if draft.isLive, let restEnds {
                    RestTimer(ends: restEnds) { self.restEnds = nil }
                        .transition(.nfArrive)
                }
                Button(draft.isLive ? "Finish" : "Review") { finish() }
                    .buttonStyle(InkButtonStyle())
                    .disabled(draft.saved(us: us).isEmpty)
                    .accessibilityIdentifier("finishWorkout")
            }
            .padding(.horizontal, Space.page)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .animation(.nfBase, value: restEnds)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if draft.isLive {
                TimelineView(.periodic(from: draft.start, by: 30)) { context in
                    Text("Started \(draft.start.formatted(date: .omitted, time: .shortened)), \(Int(draft.duration(now: context.date))) min")
                        .nfFont(.caption)
                        .foregroundStyle(Flow.train.text)
                        .contentTransition(.numericText())
                }
            }
            TextField("Workout", text: $draft.name, prompt: .placeholder("Name it, like Push day"))
                .nfFont(.title)
                .foregroundStyle(.ink)
                .focused($focus, equals: .name)
                .submitLabel(.done)
                .onSubmit(plan)
                .accessibilityIdentifier("workoutName")
            if !draft.isLive {
                HStack(spacing: 16) {
                    DatePicker("Started", selection: $draft.start, in: ...Date.now)
                        .labelsHidden()
                    HStack(spacing: 6) {
                        TextField("Minutes", value: $draft.minutes, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 48)
                            .accessibilityIdentifier("workoutMinutes")
                        Text("min").foregroundStyle(.inkMuted)
                    }
                    .nfFont(.body)
                }
            }
        }
    }

    /// The names worth one tap: what you've called your sessions, then the usual splits.
    private var starters: some View {
        let yours = today.workouts
            .filter { !($0.exercises ?? []).isEmpty }
            .sorted { $0.date > $1.date }
            .compactMap(\.workoutName)
        let names = Array((yours + ["Push", "Pull", "Legs", "Upper", "Lower", "Full body"])
            .reduce(into: [String]()) { list, name in
                if !list.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) { list.append(name) }
            }
            .prefix(8))
        return VStack(alignment: .leading, spacing: 10) {
            Text(yours.isEmpty ? "Pick one to start with a few exercises" : "Pick up where you left off")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
            FlowLayout(spacing: 8) {
                ForEach(names, id: \.self) { name in
                    Button(name) {
                        draft.name = name
                        plan()
                    }
                    .nfFont(.label)
                    .foregroundStyle(.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 40)
                    .background(.themeSurface, in: .capsule)
                    .overlay(Capsule().strokeBorder(.border))
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("start-\(name)")
                }
            }
        }
    }

    // MARK: Actions

    /// Fills in the exercises for the name, if there are none yet.
    private func plan() {
        focus = nil
        guard draft.exercises.isEmpty, !draft.name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let suggestions = WorkoutPlanner.plan(named: draft.name, history: today.workouts, library: catalog, now: draft.start)
        withAnimation(.nfBase) { draft.apply(suggestions, history: today.workouts, us: us) }
    }

    private func add(_ pick: ExercisePicker.Pick) {
        let last = WorkoutPlanner.lastTime(pick.name, in: today.workouts, before: draft.start)
        let saved = last ?? Workout.Exercise(name: pick.name, slug: pick.slug, sets: [])
        var exercise = SessionDraft.exercise(saved, isNew: false, last: last, us: us)
        exercise.slug = pick.slug ?? exercise.slug
        withAnimation(.nfBase) { draft.exercises.append(exercise) }
    }

    private func remove(_ exercise: SessionDraft.Exercise) {
        withAnimation(.nfBase) { draft.exercises.removeAll { $0.id == exercise.id } }
    }

    private func discard() {
        SessionDraft.clear()
        dismiss()
    }

    /// Works out the calories: a watch's when one recorded the session, else an estimate.
    private func finish() {
        focus = nil
        restEnds = nil
        let minutes = draft.duration()
        let interval = DateInterval(start: draft.start, duration: minutes * 60)
        Task {
            let watch = await today.health?.workout(during: interval)
            let estimate = WorkoutCalories.session(minutes: minutes, sets: draft.setCount, kg: kg)
            withAnimation(.nfBase) {
                review = Review(minutes: minutes, watch: watch, estimate: estimate, hasWeight: kg != nil)
            }
        }
    }

    private func save() {
        guard let review else { return }
        isSaving = true
        errorMessage = nil
        let name = draft.name.trimmingCharacters(in: .whitespaces)
        let exercises = draft.saved(us: us)
        let intensity: Workout.Intensity = review.minutes > 0 && Double(draft.setCount) / review.minutes > 0.4 ? .high : .medium
        Task {
            do {
                let change = WorkoutChange(workoutName: name.isEmpty ? "Strength session" : name, type: .strength,
                                           duration: review.minutes, caloriesBurned: review.kcal, intensity: intensity,
                                           exercises: exercises, calorieSource: review.source)
                // The same session already here (being edited, or imported from the watch) is
                // updated, not logged twice.
                let existing = today.workouts.first {
                    $0.id == draft.workoutID || (review.watch != nil && $0.externalId == review.watch?.externalId)
                }
                if let existing {
                    try await today.update(existing, with: change)
                } else {
                    _ = try await today.log(NewWorkout(date: draft.start, type: .strength, workoutName: change.workoutName ?? name,
                                                       duration: review.minutes, caloriesBurned: review.kcal, intensity: intensity,
                                                       externalId: review.watch?.externalId, exercises: exercises,
                                                       calorieSource: review.source))
                }
                if draft.isLive { SessionDraft.clear() }
                Toaster.shared.show("Workout saved")
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}

/// The numbers to save, once the session is over.
struct Review: Equatable {
    let minutes: Double
    let watch: HealthWorkout?
    let estimate: WorkoutCalories.Estimate
    let hasWeight: Bool
    /// Typed over the others.
    var manual: Double?

    var kcal: Double { manual ?? watch?.activeCalories?.rounded() ?? estimate.kcal }

    var source: Workout.CalorieSource {
        if manual != nil { return .manual }
        return watch?.activeCalories != nil ? .watch : .estimate
    }

    mutating func set(manual value: Double?) { manual = value }
}

// MARK: - An exercise and its sets

private struct ExerciseCard: View {
    @Binding var exercise: SessionDraft.Exercise
    let isLive: Bool
    let us: Bool
    let onDone: () -> Void
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise.name)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    if let line = subtitle {
                        Text(line)
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                }
                Spacer()
                Menu("More for \(exercise.name)", systemImage: "ellipsis") {
                    Button("Remove", systemImage: "trash", role: .destructive, action: onRemove)
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(.inkMuted)
                .frame(width: 44, height: 32)
            }

            VStack(spacing: 8) {
                ForEach(Array($exercise.sets.enumerated()), id: \.element.id) { index, $set in
                    SetRow(number: index + 1, set: $set, isTimed: exercise.isTimed, isLive: isLive, us: us,
                           exerciseName: exercise.name, onDone: onDone)
                }
            }

            HStack {
                Button {
                    var next = exercise.sets.last ?? SessionDraft.Set()
                    next.id = UUID()
                    next.isDone = false
                    withAnimation(.nfBase) { exercise.sets.append(next) }
                } label: {
                    Label("Add set", systemImage: "plus")
                        .nfFont(.label)
                        .foregroundStyle(Flow.train.text)
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("addSet-\(exercise.name)")
                Spacer()
                if exercise.sets.count > 1 {
                    Button("Remove last set") {
                        withAnimation(.nfBase) { _ = exercise.sets.popLast() }
                    }
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .frame(minHeight: 44)
                }
            }
        }
        .panel()
    }

    private var subtitle: String? {
        if let last = exercise.last, let summary = WeightUnit.summary(last.sets, us: us) { return "Last time \(summary)" }
        return exercise.isNew ? "New this time, for variety" : nil
    }
}

private struct SetRow: View {
    let number: Int
    @Binding var set: SessionDraft.Set
    let isTimed: Bool
    let isLive: Bool
    let us: Bool
    let exerciseName: String
    let onDone: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text("\(number)")
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
                .frame(width: 20, alignment: .leading)
                .accessibilityLabel("Set \(number)")
            if isTimed {
                SetNumberField(value: $set.seconds, unit: "s", label: "Seconds, set \(number) of \(exerciseName)")
            } else {
                SetNumberField(value: $set.weight, unit: WeightUnit.symbol(us: us), label: "Weight, set \(number) of \(exerciseName)",
                            decimal: true)
                Text("×")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .accessibilityHidden(true)
                SetNumberField(value: $set.reps, unit: "reps", label: "Reps, set \(number) of \(exerciseName)")
            }
            if isLive {
                Button {
                    set.isDone.toggle()
                    if set.isDone { onDone() }
                } label: {
                    Image(systemName: set.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 26))
                        .foregroundStyle(set.isDone ? Flow.train.solid : Color.borderStrong)
                        .frame(width: 44, height: 44)
                        .contentTransition(.symbolEffect(.replace))
                }
                .disabled(set.isEmpty)
                .accessibilityLabel(set.isDone ? "Set \(number) done" : "Mark set \(number) done")
                .accessibilityIdentifier("done-\(exerciseName)-\(number)")
            }
        }
        .opacity(isLive && set.isDone ? 0.6 : 1)
        .sensoryFeedback(.success, trigger: set.isDone) { _, done in done }
    }
}

/// A small number box with its unit after the number.
private struct SetNumberField: View {
    @Binding var value: Double?
    let unit: String
    let label: String
    var decimal = false

    var body: some View {
        HStack(spacing: 4) {
            TextField(label, value: $value, format: .number, prompt: .placeholder("0"))
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .accessibilityLabel(label)
            Text(unit)
                .foregroundStyle(.inkMuted)
                .accessibilityHidden(true)
        }
        .nfFont(.body)
        .padding(.horizontal, 10)
        .frame(minHeight: 44)
        .background(Color.surfaceMuted, in: .rect(cornerRadius: Radius.control))
    }
}

/// The rest between sets, counting down; tap to skip it.
private struct RestTimer: View {
    let ends: Date
    let onEnd: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = max(0, Int(ends.timeIntervalSince(context.date).rounded()))
            Button(action: onEnd) {
                HStack {
                    Text(left > 0 ? "Rest \(left / 60):\(String(format: "%02d", left % 60))" : "Rest’s over")
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .monospacedDigit()
                        .contentTransition(.numericText(countsDown: true))
                    Spacer()
                    Text(left > 0 ? "Skip" : "OK")
                        .nfFont(.label)
                        .foregroundStyle(Flow.train.text)
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Flow.train.subtle, in: .rect(cornerRadius: Radius.control))
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.warning, trigger: left == 0) { _, over in over }
            .accessibilityIdentifier("restTimer")
        }
    }
}

// MARK: - Review

private struct ReviewView: View {
    let draft: SessionDraft
    let review: Review
    let history: [Workout]
    let isSaving: Bool
    let errorMessage: String?
    let onCalories: (Double?) -> Void
    let onBack: () -> Void
    let onSave: () -> Void

    @State private var isTyping = false
    @State private var typed: Double?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(draft.name.isEmpty ? "Strength session" : draft.name)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                    Text("\(Int(review.minutes)) min, \(draft.setCount) \(draft.setCount == 1 ? "set" : "sets")")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                }

                calories

                let changes = draft.saved().compactMap { exercise -> (String, String)? in
                    let last = draft.exercises.first { $0.name == exercise.name }?.last
                    return WorkoutProgress.change(exercise, since: last).map { (exercise.name, $0) }
                }
                if !changes.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Since last time")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        ForEach(changes, id: \.0) { name, change in
                            HStack(alignment: .firstTextBaseline) {
                                Text(name).nfFont(.body).foregroundStyle(.ink)
                                Spacer()
                                Text(change).nfFont(.caption).foregroundStyle(.inkMuted)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .accessibilityIdentifier("progress")
                }

                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
            }
            .padding(.horizontal, Space.page)
            .padding(.bottom, 24)
        }
        .pinnedBottomBar {
            VStack(spacing: 4) {
                Button(action: onSave) {
                    if isSaving { ProgressView().tint(.onInk) } else { Text("Save workout") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(isSaving)
                .accessibilityIdentifier("saveWorkout")
                Button("Keep editing", action: onBack)
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .frame(minHeight: 44)
            }
            .padding(.horizontal, Space.page)
            .padding(.top, 12)
        }
    }

    private var calories: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Int(review.kcal).formatted())
                    .nfFont(.figure)
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText())
                Text("kcal burned")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workoutCalories")
            Text(sourceLine)
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
            if isTyping {
                HStack {
                    TextField("Calories", value: $typed, format: .number, prompt: .placeholder("kcal"))
                        .keyboardType(.numberPad)
                        .nfFont(.body)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Color.surfaceMuted, in: .rect(cornerRadius: Radius.control))
                        .accessibilityIdentifier("typedCalories")
                    Button("Use") {
                        onCalories(typed)
                        isTyping = false
                    }
                    .buttonStyle(OutlineButtonStyle())
                    .frame(width: 88)
                }
            } else {
                Button(review.manual == nil ? "Enter my own" : "Use the estimate instead") {
                    if review.manual == nil { isTyping = true } else { onCalories(nil) }
                }
                .nfFont(.label)
                .foregroundStyle(Flow.train.text)
                .frame(minHeight: 44)
            }
        }
        .panel()
    }

    /// Where the number came from, said plainly.
    private var sourceLine: String {
        switch review.source {
        case .manual: return "The number you entered."
        case .watch: return "From your Apple Watch, which saw your heart rate."
        case .estimate:
            let sets = "\(draft.setCount) \(draft.setCount == 1 ? "set" : "sets")"
            var line = "Estimated from \(review.hasWeight ? "your weight" : "a typical weight"), the time and \(sets), on top of what you burn at rest."
            if review.estimate.high - review.estimate.low >= 10 {
                line += " Likely between \(Int(review.estimate.low)) and \(Int(review.estimate.high))."
            }
            if !review.hasWeight { line += " Add your weight in Profile for a closer number." }
            return line
        }
    }
}

// MARK: - Adding an exercise

struct ExercisePicker: View {
    struct Pick: Equatable {
        let name: String
        let slug: String?
    }

    let catalog: [LibraryExercise]
    let onPick: (Pick) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var matches: [LibraryExercise] {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return catalog }
        return catalog.filter { exercise in
            let text = "\(exercise.name) \(exercise.muscleGroup) \(exercise.equipment)".lowercased()
            return words.allSatisfy { text.contains($0) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                let typed = query.trimmingCharacters(in: .whitespaces)
                if !typed.isEmpty, !catalog.contains(where: { $0.name.caseInsensitiveCompare(typed) == .orderedSame }) {
                    Button {
                        pick(Pick(name: typed, slug: nil))
                    } label: {
                        Label("Add “\(typed)”", systemImage: "plus")
                            .foregroundStyle(.ink)
                    }
                    .accessibilityIdentifier("addCustomExercise")
                }
                ForEach(matches) { exercise in
                    Button {
                        pick(Pick(name: exercise.name, slug: exercise.slug))
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.name).nfFont(.body).foregroundStyle(.ink)
                            Text("\(exercise.muscleGroup), \(exercise.equipment.lowercased())")
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                        }
                    }
                    .listRowBackground(Rectangle().fill(.themeSurface))
                }
            }
            .scrollContentBackground(.hidden)
            .themedBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type your own")
            .navigationTitle("Add exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }.tint(.ink)
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func pick(_ pick: Pick) {
        onPick(pick)
        dismiss()
    }
}
