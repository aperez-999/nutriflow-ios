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

    /// When sessions usually are, for what to eat before and after; asked once on Today.
    @AppStorage(SessionTime.storageKey) private var trainingTime = ""
    @AppStorage(NextMeal.hardTomorrowKey) private var hardTomorrowDay = ""
    @State private var sheet: Sheet?
    @AppStorage(WaterGoal.storageKey) private var waterGoal = WaterGoal.standard
    @State private var editingWorkout: Workout?
    @State private var tourStop: TourStop?
    @AppStorage private var welcomed: Bool
    @AppStorage private var toured: Bool
    @State private var foodEntry: FoodEntry?
    @State private var errorMessage: String?
    @AppStorage(TodayCalories.storageKey) private var caloriesShown = TodayCalories.eaten

    /// The tour of Today went to the end (not skipped): the tour of the tabs follows.
    var onTourFinished: () -> Void = {}
    /// A question for the coach, asked in a new chat.
    var onAsk: (String) -> Void = { _ in }

    init(user: User, onAsk: @escaping (String) -> Void = { _ in }, onTourFinished: @escaping () -> Void = {}) {
        self.user = user
        self.onAsk = onAsk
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
                        upNext(summary)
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
            .overlay {
                GeometryReader { proxy in
                    let top = proxy.safeAreaInsets.top
                    ThemedCanvas()
                        .mask(alignment: .top) { Rectangle().frame(height: top) }
                }
                .allowsHitTesting(false)
            }
            .sheet(item: $editingWorkout) { workout in
                EditWorkoutSheet(workout: workout, kg: store.latestKg ?? user.body.weightKg) { try await store.update(workout, with: $0); Toaster.shared.show("Workout updated") }
            }
            .sheet(item: $sheet) { sheet in
                sheetView(sheet, summary: summary)
            }
            .foodLogging($foodEntry, user: user) { Toaster.shared.show("Food logged") }
        }
    }

    // MARK: Sections

    /// The date and streak, the verdict in one sentence, and the readiness behind it.
    private func header(_ summary: DaySummary) -> some View {
        let level = summary.readiness.level
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if summary.streak > 0 {
                    StreakBadge(streak: summary.streak)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(level.verdict)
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
        // Not checked in yet: one tap on how you feel, and the button goes on to the next meal.
        let asks = summary.nextStep == .checkIn
        let step = asks ? .meal : summary.nextStep
        return VStack(spacing: Space.group) {
            if asks {
                QuickCheckIn { energy in
                    do {
                        try await store.quickCheckIn(energy)
                        Toaster.shared.show("Checked in")
                    } catch {
                        errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                    }
                } onMore: {
                    sheet = .checkIn
                }
                .tourStop(.checkIn)
                .transition(.opacity)
            }
            HStack(spacing: 12) {
            Button { run(step) } label: {
                Label(title(step, summary), systemImage: icon(step))
                    .contentTransition(.opacity)
            }
            .buttonStyle(InkButtonStyle())
            .animation(.nfBase, value: step)

            Menu {
                Button("Log meal", systemImage: Flow.fuel.icon) { foodEntry = .form(nil) }
                Button("Meal photo", systemImage: "camera") { foodEntry = .photo }
                Button("Scan a barcode", systemImage: "barcode.viewfinder") { foodEntry = .scanner }
                if !user.savedMeals.isEmpty {
                    Menu("Saved meals", systemImage: "bookmark") {
                        ForEach(user.savedMeals) { saved in
                            // A batch opens to weigh a share; any other saved meal logs whole.
                            if saved.cookedGrams == nil {
                                Button("\(saved.name), \(Int(saved.total.calories.rounded())) kcal") { logSaved(saved) }
                            } else {
                                Button("\(saved.name), batch") { foodEntry = .saved(saved) }
                            }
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
        .animation(.nfBase, value: asks)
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
                    value: summary.checkIn.map { "\($0.sleepHours.fieldText) h, \($0.waterCups)/\(waterGoal) cups" }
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

    /// What to eat next, from what you've eaten before. Hidden once nothing is left to suggest.
    @ViewBuilder private func upNext(_ summary: DaySummary) -> some View {
        let time = SessionTime(rawValue: trainingTime)
        let tomorrow = store.today.adding(days: 1).rawValue
        let hardTomorrow = hardTomorrowDay == tomorrow
        let evening = Calendar.current.component(.hour, from: .now) >= 15
        let options = store.nextMeals(goals: user.goals, trainingTime: time, hardTomorrow: hardTomorrow)
        let isNew = !store.hasHistory
        let asks = time == nil && (summary.checkIn?.minutesAvailable ?? 0) > 0
        if !options.isEmpty || isNew || asks {
            NextMealSection(options: options, isNew: isNew, asksTrainingTime: asks,
                            trainingTime: Binding(get: { time }, set: { trainingTime = $0?.rawValue ?? "" }),
                            hardTomorrow: evening && store.hasHistory
                                ? Binding(get: { hardTomorrow }, set: { hardTomorrowDay = $0 ? tomorrow : "" }) : nil,
                            onAsk: { onAsk(NextMeal.whyQuestion($0)) }) { option in
                do {
                    for food in option.plate.foods {
                        _ = try await store.log(NewMeal(again: food, as: option.kind, on: store.today))
                    }
                    Toaster.shared.show("\(option.kind.rawValue) logged")
                } catch {
                    errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                }
            }
            .transition(.opacity)
        }
    }

    /// Today at a glance: the calories left, then each meal with a check once it has food,
    /// and the workout. A tap adds to that meal, or opens the workout. Edits live on Fuel
    /// and Library.
    private func log(_ summary: DaySummary) -> some View {
        let target = FuelTargets.today(goals: user.goals, level: summary.readiness.level).calories
        let left = Double(target) - summary.calories
        return SettingsSection(title: "Today so far") {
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
            HStack(alignment: .firstTextBaseline) {
                Text(left >= 0 ? "\(Int(left.rounded()).formatted()) kcal left" : "\(Int((-left).rounded()).formatted()) kcal over")
                    .nfFont(.headline)
                    .foregroundStyle(left >= 0 ? Color.ink : Flow.fuel.text)
                    .contentTransition(.numericText())
                Spacer()
                Text("\(Int(summary.calories.rounded()).formatted()) of \(target.formatted()) eaten")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            .padding(.vertical, 14)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("caloriesLeft")
            ForEach(Meal.Kind.allCases, id: \.self) { kind in
                let foods = summary.meals.filter { $0.mealType == kind }
                RowDivider()
                doneRow(kind.rawValue, done: !foods.isEmpty, flow: .fuel,
                        detail: foods.isEmpty ? "Add" : "\(Int(foods.reduce(0) { $0 + $1.calories }.rounded()).formatted()) kcal") {
                    foodEntry = .form(kind)
                }
                .accessibilityIdentifier("todayMeal-\(kind.rawValue)")
            }
            RowDivider()
            let latest = summary.workouts.max { $0.date < $1.date }
            doneRow("Workout", done: latest != nil, flow: .train,
                    detail: latest.map { "\($0.title), \(Int($0.duration)) min" } ?? "Log") {
                if let latest { editingWorkout = latest } else { sheet = .workout }
            }
            .accessibilityIdentifier("todayWorkout")
        }
        .animation(.nfBase, value: summary.meals)
        .animation(.nfBase, value: summary.workouts)
    }

    /// A check (or an empty ring), what it is, and what's in it.
    private func doneRow(_ title: String, done: Bool, flow: Flow, detail: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(done ? flow.text : Color.inkMuted.opacity(0.5))
                    .contentTransition(.symbolEffect(.replace))
                Text(title)
                    .nfFont(.body)
                    .foregroundStyle(.ink)
                Spacer(minLength: 8)
                Text(detail)
                    .nfFont(done ? .label : .caption)
                    .foregroundStyle(done ? Color.ink : Color.inkMuted)
                    .lineLimit(1)
                    .monospacedDigit()
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(done ? "Done" : "Not yet")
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
            .compactMap { $0 }.joined(separator: ", ")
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

