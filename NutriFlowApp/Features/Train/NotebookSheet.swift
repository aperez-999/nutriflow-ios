import SwiftUI

/// Logging a workout the way it's written on paper, or said out loud. Each line is read as it is
/// typed and shown underneath, with how it compares to last time. Lines the phone can't read,
/// and anything said, go to the coach, which writes them back as plain lines to check.
struct NotebookSheet: View {
    @Environment(TodayStore.self) private var today
    @Environment(LibraryStore.self) private var library
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss

    @State private var text: String
    @State private var day: Date
    /// The workout being edited; nil for a new one.
    private let editing: Workout?

    @State private var extraMinutes = 0.0
    @State private var watch: HealthWorkout?
    @State private var dictation = Dictation()
    @State private var isReading = false
    @State private var isSaving = false
    /// The page as the coach last left it (or as it stood when reading failed), so Save saves
    /// what's there. Any edit after that makes it a new page to read.
    @State private var readText: String?
    /// A note about the page as it stands; an edit makes it stale.
    @State private var notedText: (page: String, note: String)?
    private var coachRead: Bool { readText == text }
    private var note: String? { notedText?.page == text ? notedText?.note : nil }
    @State private var errorMessage: String?
    @FocusState private var isWriting: Bool

    /// Starts listening as soon as it opens.
    private let listens: Bool

    init(text: String = "", editing: Workout? = nil, listens: Bool = false) {
        self.listens = listens
        _text = State(initialValue: text)
        _day = State(initialValue: editing?.date ?? .now)
        self.editing = editing
    }

    /// A saved workout opened as its page.
    init(editing workout: Workout) {
        let us = UnitSystem.current == .us
        self.init(text: Notebook.text(name: workout.workoutName, exercises: workout.exercises ?? [], us: us), editing: workout)
    }

    private var us: Bool { UnitSystem.current == .us }
    private var kg: Double? { today.latestKg ?? session.session?.user.body.weightKg }

    /// Names to match what's written to: their own first, then the library's.
    private var known: [String] {
        let own = today.workouts.sorted { $0.date > $1.date }.flatMap { ($0.exercises ?? []).map(\.name) }
        return own + (library.exercises?.exercises.map(\.name) ?? [])
    }

    private var page: Notebook.Page { Notebook.read(text, us: us, known: known) }
    private var minutes: Double { max(5, page.duration + extraMinutes) }

    var body: some View {
        let page = page
        SheetScaffold(title: page.title ?? (editing == nil ? "New workout" : "Workout")) {
            VStack(alignment: .leading, spacing: Space.group) {
                HStack(spacing: 8) {
                    DayChip(day: $day)
                    Spacer(minLength: 0)
                    microphone
                }
                if let message = errorMessage ?? dictation.errorMessage { ErrorNote(message: message) }

                writing
                if dictation.isListening {
                    Text(dictation.heard.isEmpty ? "Listening. Say what you did, like “bench three sets of eight at 135”." : dictation.heard)
                        .nfFont(.body)
                        .foregroundStyle(dictation.heard.isEmpty ? Color.inkMuted : Color.ink)
                        .transition(.nfArrive)
                        .accessibilityIdentifier("heard")
                }
                if text.isEmpty && !dictation.isListening { again }
                if !page.isEmpty { reading(page) }
                if let note {
                    Text(note)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .accessibilityIdentifier("notebookNote")
                }
            }
            .animation(.nfBase, value: page.lines.count)
            .animation(.nfBase, value: dictation.isListening)
            .errorFeedback(errorMessage)
        } action: {
            footer(page)
        }
        .onDisappear { dictation.stop() }
        .task { if listens { await dictation.start() } }
        .onChange(of: dictation.isListening) { _, listening in
            if !listening, !dictation.heard.isEmpty { read(spoken: dictation.heard) }
        }
        .task(id: Int(minutes)) { await matchWatch() }
    }

    // MARK: Parts

    /// The page. Plain text, one exercise a line.
    private var writing: some View {
        TextEditor(text: $text)
            .focused($isWriting)
            .nfFont(.body)
            .foregroundStyle(.ink)
            .scrollContentBackground(.hidden)
            .textInputAutocapitalization(.sentences)
            .autocorrectionDisabled()
            .frame(minHeight: 168)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.themeSurface, in: .rect(cornerRadius: Radius.control))
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Push\nBench 135 x 8, 8, 6\nDips bw x 12, 10\nBike 15 min")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted.opacity(0.7))
                        .padding(.horizontal, 17)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Workout notes")
            .accessibilityIdentifier("notebook")
    }

    /// Say it instead of writing it.
    private var microphone: some View {
        Button {
            if dictation.isListening { dictation.stop() } else {
                isWriting = false
                errorMessage = nil
                Task { await dictation.start() }
            }
        } label: {
            Label(dictation.isListening ? "Done talking" : "Say it", systemImage: dictation.isListening ? "stop.fill" : "mic")
                .nfFont(.label)
                .foregroundStyle(dictation.isListening ? Color.onInk : Flow.train.text)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(dictation.isListening ? AnyShapeStyle(Flow.train.solid) : AnyShapeStyle(Flow.train.subtle), in: .capsule)
                .symbolEffect(.pulse, isActive: dictation.isListening)
        }
        .buttonStyle(PressableStyle())
        .disabled(isReading)
        .accessibilityIdentifier("sayWorkout")
    }

    /// Past sessions to start from, with last time's numbers to beat.
    @ViewBuilder private var again: some View {
        let recent = Self.recentSessions(today.workouts)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Start from")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                FlowLayout(spacing: 8) {
                    ForEach(recent) { workout in
                        Button {
                            text = Notebook.text(name: workout.workoutName, exercises: workout.exercises ?? [], us: us)
                        } label: {
                            Text("\(workout.title), \(workout.date.formatted(.dateTime.weekday(.abbreviated)))")
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 36)
                                .overlay(Capsule().strokeBorder(Color.border))
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityIdentifier("again-\(workout.title)")
                    }
                }
            }
        }
    }

    /// What was read from each line, as it is written.
    private func reading(_ page: Notebook.Page) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(page.lines.enumerated()), id: \.offset) { index, line in
                if index > 0 { Divider().overlay(Color.border) }
                if let exercise = line.exercise {
                    ReadLine(exercise: exercise, us: us, mark: mark(for: exercise))
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(line.text)
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                            .lineLimit(2)
                        Spacer(minLength: 8)
                        Text(coachRead ? "Not a set" : "Coach reads it")
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                    .padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("notebookReading")
    }

    private func footer(_ page: Notebook.Page) -> some View {
        VStack(spacing: 10) {
            if !page.exercises.isEmpty {
                HStack(spacing: 12) {
                    Text(summary(page))
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("notebookSummary")
                    Spacer(minLength: 8)
                    Stepper("Minutes", value: $extraMinutes, in: (5 - page.duration)...600, step: 5)
                        .labelsHidden()
                        .accessibilityLabel("Minutes, \(Int(minutes))")
                }
            }
            Button(action: save) {
                if isSaving || isReading { ProgressView().tint(.onInk) } else { Text(page.unread.isEmpty || coachRead ? "Save workout" : "Read and save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(page.isEmpty || isSaving || isReading || dictation.isListening)
            .accessibilityIdentifier("saveNotebook")
        }
    }

    // MARK: Numbers

    /// "45 min, about 260 kcal", or the watch's number.
    private func summary(_ page: Notebook.Page) -> String {
        let calories = Int(calories(page).rounded())
        if watch?.activeCalories != nil { return "\(Int(minutes)) min, \(calories) kcal from your watch" }
        return "\(Int(minutes)) min, about \(calories) kcal"
    }

    /// The watch's number when it recorded this session; else timed work by its MET and
    /// lifting by the time and the sets.
    private func calories(_ page: Notebook.Page) -> Double {
        if let watched = watch?.activeCalories { return watched.rounded() }
        let weight = kg ?? WorkoutCalories.fallbackKg
        let timed = page.exercises.filter { $0.sets.allSatisfy { $0.reps == nil } }
        let cardio = timed.reduce(0.0) { total, exercise in
            let seconds = exercise.sets.compactMap(\.seconds).reduce(0, +)
            return total + WorkoutCalories.fromMET(Notebook.met(for: exercise.name), minutes: seconds / 60, kg: weight)
        }
        let liftedMinutes = minutes - timed.flatMap(\.sets).compactMap(\.seconds).reduce(0, +) / 60
        let liftedSets = page.setCount - timed.flatMap(\.sets).count
        let lifting = liftedSets > 0 ? WorkoutCalories.session(minutes: max(liftedMinutes, 5), sets: liftedSets, kg: weight).kcal : 0
        return (cardio + lifting).rounded()
    }

    /// "5 lb more than last time", or "Best yet" when it beats every session before.
    private func mark(for exercise: Workout.Exercise) -> String? {
        let before = today.workouts.filter { $0.id != editing?.id && $0.date < day.addingTimeInterval(60) }
        let past = before.flatMap { ($0.exercises ?? []).filter { $0.name.caseInsensitiveCompare(exercise.name) == .orderedSame } }
        guard !past.isEmpty else { return nil }
        let top = exercise.sets.compactMap(\.weightKg).max() ?? 0
        let best = past.flatMap(\.sets).compactMap(\.weightKg).max() ?? 0
        if top > 0, top > best + 0.1 { return "Best yet" }
        return WorkoutProgress.change(exercise, since: WorkoutPlanner.lastTime(exercise.name, in: before, before: day.addingTimeInterval(60)), us: us)
    }

    // MARK: Actions

    /// The watch's record of a session done just now, when there is one.
    private func matchWatch() async {
        guard Calendar.current.isDateInToday(day), !page.isEmpty else { watch = nil; return }
        let end = editing.map { $0.date.addingTimeInterval($0.duration * 60) } ?? .now
        watch = await today.health?.workout(during: DateInterval(start: end.addingTimeInterval(-minutes * 60), end: end))
    }

    /// What was said, read by the coach and added as lines.
    private func read(spoken: String) {
        Task {
            guard let read = await coachReading(of: spoken) else { return }
            let lines = (read.exercises ?? []).map { Notebook.line($0, us: us) }
            var rows = text.isEmpty ? [read.workoutName] : [text]
            rows += lines.isEmpty && read.type == .cardio ? ["\(read.workoutName) \(Int(read.duration)) min"] : lines
            text = rows.joined(separator: "\n")
            if lines.isEmpty && read.type != .cardio {
                notedText = (text, "No sets heard. Add them as lines, like “Squat 3x5 @ 225”.")
            }
        }
    }

    /// The whole page read by the coach: the lines the phone couldn't read become sets.
    private func readPage() {
        Task {
            guard let read = await coachReading(of: text) else { return }
            let readExercises = read.exercises ?? []
            guard !readExercises.isEmpty else {
                readText = text
                notedText = (text, "Your coach couldn't find more sets. Save to keep what was read.")
                return
            }
            let title = page.title ?? read.workoutName
            text = Notebook.text(name: title, exercises: readExercises, us: us)
            readText = text
            notedText = (text, "Your coach wrote these out. Check them, then save.")
        }
    }

    private func coachReading(of words: String) async -> WorkoutEstimate.Read? {
        isReading = true
        errorMessage = nil
        defer { isReading = false }
        do {
            return try await session.authorized { try await $0.estimateWorkout(String(words.prefix(1500)), token: $1) }.workout
        } catch {
            errorMessage = (error as? APIError)?.message ?? "That couldn't be read right now. Write it as lines, or try again."
            readText = text
            return nil
        }
    }

    private func save() {
        isWriting = false
        let page = page
        if !page.unread.isEmpty && !coachRead {
            readPage()
            return
        }
        guard !page.exercises.isEmpty else {
            errorMessage = "Nothing to save yet. Write a line like “Squat 3x5 @ 225”."
            return
        }
        isSaving = true
        errorMessage = nil
        let kcal = calories(page)
        let source: Workout.CalorieSource = watch?.activeCalories != nil ? .watch : .estimate
        let intensity: Workout.Intensity = page.isCardio ? .medium : (Double(page.setCount) / minutes > 0.4 ? .high : .medium)
        let name = page.title ?? Self.name(for: page)
        let change = WorkoutChange(workoutName: name, type: page.isCardio ? .cardio : .strength, duration: minutes,
                                   caloriesBurned: kcal, intensity: intensity, exercises: page.exercises, calorieSource: source)
        let start = editing?.date ?? (Calendar.current.isDateInToday(day) ? Date.now.addingTimeInterval(-minutes * 60) : day)
        Task {
            do {
                try await today.record(change, date: start, externalId: watch?.externalId, replacing: editing?.id)
                Toaster.shared.show("Workout saved")
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }

    // MARK: Helpers

    /// A name when the page has no title: the one exercise or cardio done, else a plain one.
    static func name(for page: Notebook.Page) -> String {
        if page.isCardio || page.exercises.count == 1, let first = page.exercises.first { return first.name }
        return "Strength session"
    }

    /// The last few sessions written set by set, one per name, newest first.
    static func recentSessions(_ workouts: [Workout]) -> [Workout] {
        var seen = Set<String>()
        return workouts
            .filter { !($0.exercises ?? []).isEmpty }
            .sorted { $0.date > $1.date }
            .filter { seen.insert($0.title.lowercased()).inserted }
            .prefix(3)
            .map { $0 }
    }
}

/// One line as read: the exercise, its sets, and how it compares.
private struct ReadLine: View {
    let exercise: Workout.Exercise
    let us: Bool
    let mark: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(exercise.name)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                if let mark {
                    Text(mark)
                        .nfFont(.caption)
                        .foregroundStyle(Flow.train.text)
                }
            }
            Spacer(minLength: 8)
            Text(Notebook.setsText(exercise.sets, us: us))
                .nfFont(.body)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
