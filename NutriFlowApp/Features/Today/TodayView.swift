import SwiftUI

/// Today: the verdict and why, one button for the next step (everything else behind +), the
/// three flows in a line each, and what's been logged. Details open in place.
struct TodayView: View {
    enum Sheet: String, Identifiable {
        case checkIn, readiness, workout, goals
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let user: User

    @State private var sheet: Sheet?
    @AppStorage(WaterGoal.storageKey) private var waterGoal = WaterGoal.standard
    @State private var editingMeal: Meal?
    @State private var editingWorkout: Workout?
    @State private var tourStop: TourStop?
    @AppStorage private var welcomed: Bool
    @AppStorage private var toured: Bool
    @State private var foodEntry: FoodEntry?
    @State private var errorMessage: String?
    @State private var showsAllLogged = false
    @AppStorage(TodayCalories.storageKey) private var caloriesShown = TodayCalories.eaten

    /// The tour of Today went to the end (not skipped): the tour of the tabs follows.
    var onTourFinished: () -> Void = {}

    init(user: User, onTourFinished: @escaping () -> Void = {}) {
        self.user = user
        self.onTourFinished = onTourFinished
        _welcomed = AppStorage(wrappedValue: false, Onboarding.doneKey(user.id))
        _toured = AppStorage(wrappedValue: false, Onboarding.tourKey(user.id))
    }

    var body: some View {
        let summary = store.summary(goals: user.goals)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    if case .failed(let message) = store.phase {
                        failure(message)
                    } else {
                        if let errorMessage {
                            ErrorNote(message: errorMessage)
                        }
                        header(summary)
                        actions(summary)
                        flows(summary)
                        log(summary)
                    }
                }
                .screenPadding()
                .redacted(reason: store.phase == .loading ? .placeholder : [])
                .allowsHitTesting(store.phase != .loading)
                .animation(.nfBase, value: store.phase)
                .errorFeedback(errorMessage)
            }
            .themedBackground()
            .tour($tourStop, onFinish: onTourFinished)
            .onChange(of: tourStop) { _, stop in
                if stop == nil { toured = true }
            }
            .task(id: [welcomed, store.phase == .loaded]) {
                // The tour follows the welcome, once Today has something to point at.
                if welcomed && !toured && store.phase == .loaded && tourStop == nil {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.nfBase) { tourStop = .checkIn }
                }
            }
            .refreshable { await store.load() }
            .toolbar(.hidden, for: .navigationBar)
            // No bar on Today, so the page scrolls under a strip of the canvas, not the clock.
            .overlay(alignment: .top) {
                Color.canvas
                    .ignoresSafeArea(edges: .top)
                    .frame(height: 0)
            }
            .sheet(item: $editingWorkout) { workout in
                EditWorkoutSheet(workout: workout, kg: store.latestKg ?? user.body.weightKg) { try await store.update(workout, with: $0); Toaster.shared.show("Workout updated") }
            }
            .sheet(item: $editingMeal) { meal in
                EditMealSheet(meal: meal) { try await store.update(meal, with: $0); Toaster.shared.show("Food updated") }
            }
            .sheet(item: $sheet) { sheet in
                sheetView(sheet, summary: summary)
            }
            .foodLogging($foodEntry, user: user) { Toaster.shared.show("Food logged") }
        }
    }

    // MARK: Sections

    /// The greeting and streak, the verdict in one sentence, and the readiness behind it.
    private func header(_ summary: DaySummary) -> some View {
        let level = summary.readiness.level
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text("\(Greeting.forHour(Calendar.current.component(.hour, from: .now))), \(user.username).")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if summary.streak > 0 {
                    StreakBadge(streak: summary.streak)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("\(level.verdict).")
                    .nfFont(.hero)
                    .foregroundStyle(level.flow.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.opacity)
                    .accessibilityAddTraits(.isHeader)
                Text(store.dayPlan(goals: user.goals)?.sentence ?? summary.readiness.shortRecommendation)
                    .nfFont(.body)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            readiness(summary)
                .padding(.top, 4)
        }
        .padding(.top, 8)
        .animation(.nfBase, value: level)
    }

    /// The score as a small ring and where it comes from; a tap shows why.
    private func readiness(_ summary: DaySummary) -> some View {
        Button { sheet = .readiness } label: {
            HStack(spacing: 12) {
                ScoreRing(score: summary.readiness.score, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Readiness \(summary.readiness.score)")
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Text(readinessDetail(summary))
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Readiness \(summary.readiness.score) of 100. \(readinessDetail(summary))")
        .accessibilityHint("Shows why")
        .accessibilityIdentifier("readinessCard")
        .tourStop(.readiness)
    }

    /// One button for the next step, and + for every other way to log.
    private func actions(_ summary: DaySummary) -> some View {
        let step = summary.nextStep
        return HStack(spacing: 12) {
            Button { run(step) } label: {
                Label(title(step, summary), systemImage: icon(step))
                    .contentTransition(.opacity)
            }
            .buttonStyle(InkButtonStyle())
            .tourStop(.checkIn)
            .animation(.nfBase, value: step)

            Menu {
                Button("Log meal", systemImage: Flow.fuel.icon) { foodEntry = .form(nil) }
                Button("Meal photo", systemImage: "camera") { foodEntry = .photo }
                Button("Scan a barcode", systemImage: "barcode.viewfinder") { foodEntry = .scanner }
                if !user.savedMeals.isEmpty {
                    Menu("Saved meals", systemImage: "bookmark") {
                        ForEach(user.savedMeals) { saved in
                            Button("\(saved.name) · \(Int(saved.total.calories.rounded())) kcal") { logSaved(saved) }
                        }
                    }
                }
                Button("Log workout", systemImage: Flow.train.icon) { sheet = .workout }
                Divider()
                Button(summary.checkIn == nil ? "Check in" : "Edit check-in", systemImage: "checklist") { sheet = .checkIn }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.ink)
                    .frame(width: 50, height: 50)
                    .background(.surface, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(.border))
            }
            .accessibilityLabel("More ways to log")
            .accessibilityIdentifier("moreActions")
            .tourStop(.logMeal)
        }
    }

    /// A saved meal straight into the diary, as the meal for this time of day.
    private func logSaved(_ saved: SavedMeal) {
        errorMessage = nil
        let kind = Meal.Kind.forHour(Calendar.current.component(.hour, from: .now))
        Task {
            do {
                try await store.log(NewMeal(saved: saved, as: kind, on: DayKey(.now)))
                Toaster.shared.show("\(saved.name) logged")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }

    /// Fuel, training and recovery, a line each.
    private func flows(_ summary: DaySummary) -> some View {
        let goals = user.goals
        let targets = FuelTargets.today(goals: goals, level: summary.readiness.level)
        let eaten = Int(summary.calories.rounded())
        let fuelValue = caloriesShown == .left
            ? "\(max(targets.calories - eaten, 0).formatted()) kcal left"
            : "\(eaten.formatted()) / \(targets.calories.formatted()) kcal"
        let fuelStatus = eaten == 0 ? "Nothing eaten yet" : Double(eaten) >= Double(targets.calories) * 0.9 ? "On target" : "In progress"
        let weekLeft = max(goals.weeklyWorkouts - summary.weeklyWorkouts, 0)

        return SettingsSection(title: "Your day") {
            FlowRow(flow: .fuel, value: fuelValue,
                    fraction: targets.calories > 0 ? summary.calories / Double(targets.calories) : 0,
                    advice: summary.plan.fuel,
                    status: "\(Int(summary.protein.rounded())) of \(targets.protein) g protein. \(fuelStatus).")
            RowDivider()
            FlowRow(flow: .train, value: "\(summary.weeklyWorkouts) / \(goals.weeklyWorkouts) sessions",
                    fraction: goals.weeklyWorkouts > 0 ? Double(summary.weeklyWorkouts) / Double(goals.weeklyWorkouts) : 0,
                    advice: summary.plan.train,
                    status: "\(summary.plan.workoutIntensity) intensity today. \(weekLeft == 0 ? "Week goal hit" : "\(weekLeft) to go this week").") {
                textButton("Change weekly goal") { sheet = .goals }
            }
            RowDivider()
            FlowRow(flow: .recover,
                    value: summary.checkIn.map { "\($0.sleepHours.fieldText) h · \($0.waterCups)/\(waterGoal) cups" }
                        ?? (store.waterToday > 0 ? "\(store.waterToday)/\(waterGoal) cups" : "Not checked in"),
                    fraction: Double(store.waterToday) / Double(max(waterGoal, 1)),
                    advice: summary.plan.recover,
                    status: summary.checkIn.map(recoverFacts) ?? "Check in to add how you feel.") {
                WaterBottle(cups: store.waterToday, goal: waterGoal,
                            onAdd: { store.setWater(cups: store.waterToday + 1) },
                            onRemove: { store.setWater(cups: store.waterToday - 1) })
                    .padding(.vertical, 4)
                textButton(summary.checkIn == nil ? "Check in" : "Edit check-in") { sheet = .checkIn }
            }
        }
    }

    /// What's been logged today, newest first: two, and the rest on request.
    private func log(_ summary: DaySummary) -> some View {
        let entries = (summary.meals.map(LogEntry.meal) + summary.workouts.map(LogEntry.workout))
            .sorted { $0.date > $1.date }
        let shown = showsAllLogged ? entries : Array(entries.prefix(2))
        return SettingsSection(title: "Logged today") {
            if store.pendingCount > 0 {
                Label(store.pendingCount == 1 ? "1 waiting to send. It goes when you’re back online."
                      : "\(store.pendingCount) waiting to send. They go when you’re back online.",
                      systemImage: "icloud.and.arrow.up")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .padding(.top, 12)
                    .transition(.opacity)
                    .accessibilityIdentifier("pendingNote")
            }
            if entries.isEmpty {
                Text("Nothing logged yet today.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .padding(.vertical, 16)
            }
            ForEach(shown) { entry in
                if entry.id != shown.first?.id { RowDivider() }
                row(entry)
                    .padding(.vertical, 6)
                    .transition(.nfArrive)
            }
            if entries.count > 2 {
                RowDivider()
                Button(showsAllLogged ? "Show less" : "Show all \(entries.count)") {
                    withAnimation(.nfExpand) { showsAllLogged.toggle() }
                }
                .nfFont(.label)
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity, minHeight: 48)
                .accessibilityIdentifier("showAllLogged")
            }
        }
        .animation(.nfBase, value: summary.meals)
        .animation(.nfBase, value: summary.workouts)
    }

    @ViewBuilder
    private func row(_ entry: LogEntry) -> some View {
        switch entry {
        case .workout(let workout):
            LogRow(
                flow: .train,
                title: workout.title,
                detail: [workout.activity ?? workout.type.rawValue, workout.pace(),
                         workout.isFromHealth ? "Apple Health" : nil]
                    .compactMap { $0 }.joined(separator: " · "),
                figure: "\(Int(workout.duration)) min",
                extra: .init(title: "Edit", systemImage: "pencil") { editingWorkout = workout }
            ) { delete { try await store.delete(workout) } }
        case .meal(let meal):
            LogRow(
                flow: .fuel,
                title: meal.foodName,
                detail: meal.mealType.rawValue,
                figure: "\(Int(meal.calories.rounded())) kcal",
                extra: .init(title: "Edit", systemImage: "pencil") { editingMeal = meal }
            ) { delete { try await store.delete(meal) } }
        }
    }

    /// An underlined text action inside an open row.
    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .nfFont(.label)
            .foregroundStyle(.ink)
            .underline()
            .padding(.top, 4)
            .frame(minHeight: 44, alignment: .leading)
    }

    private func run(_ step: DaySummary.Step) {
        switch step {
        case .checkIn: sheet = .checkIn
        case .meal: foodEntry = .form(nil)
        case .workout: sheet = .workout
        }
    }

    private func title(_ step: DaySummary.Step, _ summary: DaySummary) -> String {
        switch step {
        case .checkIn: "Check in"
        case .meal: "Log \(Meal.Kind.forHour(Calendar.current.component(.hour, from: .now)).rawValue.lowercased())"
        case .workout: "Log workout"
        }
    }

    private func icon(_ step: DaySummary.Step) -> String {
        switch step {
        case .checkIn: "checklist"
        case .meal: Flow.fuel.icon
        case .workout: Flow.train.icon
        }
    }

    private func count(_ n: Int, _ noun: String) -> String { "\(n) \(noun)\(n == 1 ? "" : "s")" }

    private func failure(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Today didn’t load.")
                .nfFont(.title)
                .foregroundStyle(.ink)
            ErrorNote(message: message)
            Button("Try again") { Task { await store.load() } }
                .buttonStyle(InkButtonStyle())
        }
        .padding(.top, 24)
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetView(_ sheet: Sheet, summary: DaySummary) -> some View {
        switch sheet {
        case .readiness:
            ReadinessSheet(readiness: summary.readiness, checkIn: summary.checkIn) { self.sheet = .checkIn }
        case .checkIn:
            CheckInSheet(
                checkIn: summary.checkIn ?? { var fresh = CheckIn.starting(on: store.today); fresh.waterCups = store.waterToday; return fresh }(),
                isUpdate: summary.checkIn != nil,
                goals: user.goals,
                calories: summary.calories,
                health: store.health,
                lastWorkout: store.lastWorkoutBeforeToday,
                preview: { Readiness(meals: store.meals, workouts: store.workouts, checkIn: $0) },
                onSave: {
                    try await store.save($0)
                    Toaster.shared.show("Checked in")
                },
                savedWeightKg: store.todaysWeight?.kg,
                onSaveWeight: { kg, fromHealth in try await store.saveWeight(kg: kg, fromHealth: fromHealth) }
            )
        case .workout:
            LogWorkoutSheet(
                kg: store.latestKg ?? user.body.weightKg,
                history: store.workouts.sorted { $0.date > $1.date },
                estimate: { description in try await session.authorized { try await $0.estimateWorkout(description, token: $1) } },
                onSave: { try await store.log($0); Toaster.shared.show("Workout logged") }
            )
        case .goals:
            GoalsSheet(goals: user.goals, onSave: { try await store.updateGoals($0); Toaster.shared.show("Goal saved") })
        }
    }

    // MARK: Helpers

    /// "Slept 7 h · energy OK · sore legs", from the check-in.
    private func recoverFacts(_ checkIn: CheckIn) -> String {
        let sore = checkIn.soreAreas.map { $0.isEmpty ? "nothing sore" : "sore " + $0.map(\.rawValue).joined(separator: ", ") }
        return ["Slept \(checkIn.sleepHours.fieldText) h", "energy \(EnergyChoice(rating: checkIn.energy).spoken)", sore]
            .compactMap { $0 }.joined(separator: " · ")
    }


    private func readinessDetail(_ summary: DaySummary) -> String {
        summary.checkIn == nil ? "Your logs only. Check in to add how you feel." : "Your logs and today’s check-in. See why."
    }

    private func delete(_ action: @escaping () async throws -> Void) {
        errorMessage = nil
        Task {
            do {
                try await action()
                Toaster.shared.show("Deleted", systemImage: "trash")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

enum Greeting {
    static func forHour(_ hour: Int) -> String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
    }
}

/// A meal or a workout in Today's log, newest first across both.
private enum LogEntry: Identifiable {
    case meal(Meal)
    case workout(Workout)

    var id: String {
        switch self {
        case .meal(let meal): "meal-\(meal.id)"
        case .workout(let workout): "workout-\(workout.id)"
        }
    }

    var date: Date {
        switch self {
        case .meal(let meal): meal.date
        case .workout(let workout): workout.date
        }
    }
}
