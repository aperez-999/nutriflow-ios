import SwiftUI

/// Today: the day and its plan, one button for the next step (everything else behind +), the
/// three flows in a line each, and what's been logged. Details open in place.
struct TodayView: View {
    enum Sheet: String, Identifiable {
        case checkIn, workout, week, plan
        var id: String { rawValue }
    }

    @Environment(SessionStore.self) private var session
    @Environment(TodayStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.openDestination) private var openDestination
    let user: User

    /// When sessions usually are, for what to eat before and after; asked once on Today.
    @AppStorage(SessionTime.storageKey) private var trainingTime = ""
    @State private var sheet: Sheet?
    @AppStorage(WaterGoal.storageKey) private var waterGoal = WaterGoal.standard
    @AppStorage(WeekStart.storageKey) private var weekStart = WeekStart.monday.rawValue
    @AppStorage(WeekReview.hiddenKey) private var hiddenWeek = ""
    @State private var editingWorkout: Workout?
    @State private var foodEntry: FoodEntry?
    @AppStorage(Suggestions.storageKey) private var suggestionsOn = true
    /// An Up next plate, open to check and log.
    @State private var plate: NextMeal?
    @State private var errorMessage: String?
    @AppStorage(TodayCalories.storageKey) private var caloriesShown = TodayCalories.eaten
    /// How you feel was just tapped: the check-in card stays to ask the time.
    @State private var asksTime = false
    /// A live session started from today's plan, open once the plan's sheet has gone.
    @State private var live: LiveSession?
    @State private var next: Sheet?
    @State private var nextLive: LiveSession?

    struct LiveSession: Identifiable {
        let id = UUID()
        let draft: SessionDraft
    }

    /// A question for the coach, asked in a new chat.
    var onAsk: (String) -> Void = { _ in }

    /// The tour of Today waits to be shown, once, after the welcome.
    @AppStorage private var tourPending: Bool
    @State private var tourStop: Tour.Stop?

    init(user: User, onAsk: @escaping (String) -> Void = { _ in }) {
        self.user = user
        self.onAsk = onAsk
        _tourPending = AppStorage(wrappedValue: false, Tour.key(user.id))
    }

    var body: some View {
        let summary = store.summary(goals: user.goals)
        NavigationStack {
            ScrollViewReader { scroller in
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
                        lastWeek
                        upNext(summary)
                        flows(summary)
                            .tourStop(.day)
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
            .refreshable { await store.load() }
            .overlayPreferenceValue(TourAnchors.self) { anchors in
                if tourStop != nil {
                    TourOverlay(anchors: anchors, stop: $tourStop) {
                        withAnimation(.nfBase) { tourStop = nil }
                        tourPending = false
                    }
                }
            }
            .onChange(of: tourStop) { _, stop in
                guard let stop else { return }
                withAnimation(.nfExpand) { scroller.scrollTo(stop, anchor: .center) }
            }
            .task(id: tourPending && store.phase != .loading) {
                guard tourPending, store.phase != .loading, tourStop == nil else { return }
                // Once the welcome has slid away.
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                withAnimation(.nfBase) { tourStop = Tour.Stop.allCases.first }
            }
            }
            .toolbar(tourStop == nil ? .visible : .hidden, for: .tabBar)
            .toolbar(.hidden, for: .navigationBar)
            // No bar on Today, so the page scrolls under a strip of the canvas, not the clock:
            // an inset of no height at the top of the safe area, its background grown up to
            // cover the status bar and nothing of the page.
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .background(.themeCanvas, ignoresSafeAreaEdges: .top)
                    .accessibilityHidden(true)
            }
            .sheet(item: $editingWorkout) { workout in
                EditWorkoutSheet(workout: workout, kg: store.latestKg ?? user.body.weightKg) { try await store.update(workout, with: $0); Toaster.shared.show("Workout updated") }
            }
            .sheet(item: $sheet, onDismiss: {
                // The plan's sheet hands on to the check-in, a live session or the notebook.
                if let nextLive { live = nextLive; self.nextLive = nil }
                if let next { sheet = next; self.next = nil }
            }) { sheet in
                sheetView(sheet, summary: summary)
            }
            .sheet(item: $live) { live in
                WorkoutSessionSheet(draft: live.draft)
            }
            .foodLogging($foodEntry, user: user) { Toaster.shared.show("Food logged") }
            .sheet(item: $plate) { option in
                PlateSheet(option: option, day: store.today) { _ = try await store.log($0) } onDone: {
                    Toaster.shared.show("\(option.kind.rawValue) logged")
                }
            }
        }
    }

    // MARK: Sections

    /// A hello, the day and the streak, and today's plan once the check-in says how long there is.
    private func header(_ summary: DaySummary) -> some View {
        let plan = store.dayPlan(summary)
        return VStack(alignment: .leading, spacing: 6) {
            Text(Greeting.text(hour: Calendar.current.component(.hour, from: .now), name: user.username))
                .nfFont(.headline)
                .foregroundStyle(.inkMuted)
                .lineLimit(1)
                .accessibilityIdentifier("greeting")
            HStack(alignment: .firstTextBaseline) {
                Text(Date.now.formatted(.dateTime.weekday(.wide)))
                    .nfFont(.display)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                // From two days: a one-day streak says nothing yet.
                if summary.streak >= 2 {
                    StreakBadge(streak: summary.streak)
                }
            }
            Text(Date.now.formatted(.dateTime.month(.wide).day()))
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
            if let plan {
                planCard(plan)
                    .padding(.top, 12)
                    .transition(.nfArrive)
            }
        }
        .padding(.top, 8)
        .animation(.nfExpand, value: plan)
    }

    /// Today's session from the check-in; a tap opens it, to start or change it.
    private func planCard(_ plan: DayPlan) -> some View {
        Button { sheet = .plan } label: {
            HStack(spacing: 12) {
                FlowIcon(flow: plan.isRest ? .recover : .train)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.session)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Text(plan.detail)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentTransition(.opacity)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
            .panel(padding: 16)
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Today: \(plan.session). \(plan.detail)")
        .accessibilityHint("Shows today’s session")
        .accessibilityIdentifier("todayPlan")
    }

    /// One button for the next step, and + for every other way to log.
    private func actions(_ summary: DaySummary) -> some View {
        // Not checked in yet: how you feel, then the time to train, and the button goes on to
        // the next meal.
        let asks = summary.nextStep == .checkIn
        let timeLeft = asksTime && summary.checkIn != nil && summary.checkIn?.minutesAvailable == nil
        let step = asks ? .meal : summary.nextStep
        return VStack(spacing: Space.group) {
            if asks || timeLeft {
                QuickCheckIn(asksTime: timeLeft) { energy in
                    asksTime = true
                    do {
                        try await store.quickCheckIn(energy)
                    } catch {
                        asksTime = false
                        errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                    }
                } onTime: { time in
                    do {
                        if let time { try await store.setTimeToTrain(time) } else { Toaster.shared.show("Checked in") }
                        asksTime = false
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
            Button { run(step, summary) } label: {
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
                    .background(.themeSurface, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(.border))
            }
            .accessibilityLabel("More ways to log")
            .accessibilityIdentifier("moreActions")
            }
            .tourStop(.log)
        }
        .animation(.nfBase, value: asks || timeLeft)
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

    /// Fuel, training and recovery, a line each. Fuel opens the diary, Train the Train tab
    /// with the week's days under it, and Recover the check-in, with water's − and + on its line.
    private func flows(_ summary: DaySummary) -> some View {
        let goals = user.goals
        let targets = FuelTargets(goals: goals)
        let eaten = Int(summary.calories.rounded())
        let fuelValue = caloriesShown == .left
            ? "\(max(targets.calories - eaten, 0).formatted()) kcal left"
            : "\(eaten.formatted()) / \(targets.calories.formatted()) kcal"
        let start = WeekStart(rawValue: weekStart) ?? .monday
        let first = start.start(of: store.today)
        let days = (0..<7).map { first.adding(days: $0) }
        let trained = Set(store.workouts.map { DayKey($0.date) }).intersection(days)
        let cups = store.waterToday

        return SettingsSection(title: "Your day") {
            FlowRow(flow: .fuel, detail: "\(Int(summary.protein.rounded())) of \(targets.protein) g protein",
                    value: fuelValue, action: { openDestination(.fuel) }) {
                EmptyView()
            } below: {
                FillBar(fraction: targets.calories > 0 ? summary.calories / Double(targets.calories) : 0,
                        color: Flow.fuel.solid, track: Color.ink.opacity(0.06), height: 4)
            }
            RowDivider()
            FlowRow(flow: .train,
                    detail: trained.count >= goals.weeklyWorkouts ? "Goal of \(goals.weeklyWorkouts) reached"
                        : "Goal is \(goals.weeklyWorkouts) a week",
                    value: "\(trained.count) this week", action: { openDestination(.train) }) {
                EmptyView()
            } below: {
                WeekDots(days: days, initials: start.initials, trained: trained, today: store.today)
            }
            RowDivider()
            FlowRow(flow: .recover,
                    detail: summary.checkIn.map(recoverFacts) ?? "Not checked in",
                    action: { sheet = .checkIn }) {
                HStack(spacing: 8) {
                    StepButton(systemImage: "minus", label: "Remove a cup", isEnabled: cups > 0) {
                        store.setWater(cups: cups - 1)
                    }
                    .accessibilityIdentifier("waterRemove")
                    VStack(spacing: 0) {
                        Text("\(cups)/\(waterGoal)")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(cups)))
                        Text("cups")
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                    }
                    .frame(minWidth: 36)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("waterCups")
                    StepButton(systemImage: "plus", label: "Add a cup", isEnabled: cups < 30) {
                        store.setWater(cups: cups + 1)
                    }
                    .accessibilityIdentifier("waterAdd")
                }
                .haptic(.selection, trigger: cups)
            } below: {
                FillBar(fraction: Double(cups) / Double(max(waterGoal, 1)),
                        color: Flow.recover.solid, track: Color.ink.opacity(0.06), height: 4)
                    .animation(.nfFill, value: cups)
            }
        }
    }

    /// What to eat next, from what you've eaten before. Hidden once nothing is left to suggest.
    @ViewBuilder private func upNext(_ summary: DaySummary) -> some View {
        let time = SessionTime(rawValue: trainingTime)
        let options = store.nextMeals(goals: user.goals, trainingTime: time)
        let asks = time == nil && (summary.checkIn?.minutesAvailable ?? 0) > 0
        if suggestionsOn && (!options.isEmpty || asks) {
            NextMealSection(options: options, asksTrainingTime: asks,
                            trainingTime: Binding(get: { time }, set: { trainingTime = $0?.rawValue ?? "" }),
                            onAsk: { onAsk(NextMeal.whyQuestion($0)) },
                            onOpen: { plate = $0 })
            .transition(.opacity)
        }
    }

    /// Today at a glance: the calories left, then each meal with a check once it has food,
    /// and the workout. A tap adds to that meal, or opens the workout. Edits live on Fuel
    /// and Library.
    private func log(_ summary: DaySummary) -> some View {
        let target = FuelTargets(goals: user.goals).calories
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

    private func run(_ step: DaySummary.Step, _ summary: DaySummary) {
        switch step {
        case .checkIn: sheet = .checkIn
        case .meal: foodEntry = .form(nextMeal(summary))
        case .workout: sheet = .workout
        }
    }

    private func title(_ step: DaySummary.Step, _ summary: DaySummary) -> String {
        switch step {
        case .checkIn: "Check in"
        case .meal: "Log \(nextMeal(summary).rawValue.lowercased())"
        case .workout: "Log workout"
        }
    }

    /// The first meal not logged yet, as Up next has it: lunch once breakfast is in. Late at
    /// night, the meal for the hour.
    private func nextMeal(_ summary: DaySummary) -> Meal.Kind {
        let hour = Calendar.current.component(.hour, from: .now)
        return NextMeal.nextKind(loggedToday: Set(summary.meals.map(\.mealType)), hour: hour, kinds: Meal.Kind.allCases)?.next
            ?? .forHour(hour)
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
        case .checkIn:
            CheckInSheet(
                checkIn: summary.checkIn ?? { var fresh = CheckIn.starting(on: store.today); fresh.waterCups = store.waterToday; return fresh }(),
                isUpdate: summary.checkIn != nil,
                health: store.health,
                plan: { store.plan(for: $0, level: Readiness(meals: store.meals, workouts: store.workouts, checkIn: $0).level) },
                onSave: {
                    try await store.save($0)
                    Toaster.shared.show("Checked in")
                },
                savedWeightKg: store.todaysWeight?.kg,
                onSaveWeight: { try await store.saveWeight(kg: $0, fromHealth: true) }
            )
        case .workout:
            NotebookSheet()
        case .plan:
            if let plan = store.dayPlan(summary) {
                PlanSheet(plan: plan, options: planOptions,
                          onChoose: { choose($0, summary: summary) },
                          onStart: { start(plan, $0) },
                          onCheckIn: { hand(to: .checkIn) })
            }
        case .week:
            WeekReviewSheet(review: weekReview, onAsk: { question in
                self.sheet = nil
                onAsk(question)
            })
        }
    }

    // MARK: Today's plan

    /// The split's days first, then the usual kinds of day.
    private var planOptions: [SplitDay] {
        let split = user.coachStyle.split.flatMap(SplitProgram.init(rawValue:))?.days ?? []
        var seen = Set<SplitDay>()
        return (split + [.push, .pull, .legs, .upper, .lower, .fullBody, .cardio]).filter { seen.insert($0).inserted }
    }

    /// Sets today to a kind of session or rest; picking what the plan would pick clears the choice.
    private func choose(_ choice: PlanChoice, summary: DaySummary) {
        guard let checkIn = summary.checkIn else { return }
        let picked = store.plan(for: checkIn, level: summary.readiness.level, choice: nil)
        let same = choice == .rest ? picked.isRest : picked.focus.map { PlanChoice.day($0) } == choice
        withAnimation(.nfBase) { store.choose(same ? nil : choice) }
    }

    /// A session for the plan's day, live, with last time's exercises; on a rest day, the notebook.
    private func start(_ plan: DayPlan, _ exercises: [WorkoutPlanner.Suggestion]) {
        guard let focus = plan.focus else { return hand(to: .workout) }
        // A live session not finished yet comes back instead of being replaced.
        if let unfinished = SessionDraft.load(), unfinished.isLive {
            nextLive = LiveSession(draft: unfinished)
        } else {
            var draft = SessionDraft.live()
            draft.name = focus.planTitle
            draft.apply(exercises, history: store.workouts)
            nextLive = LiveSession(draft: draft)
        }
        sheet = nil
    }

    /// Closes the open sheet and opens another once it's gone.
    private func hand(to following: Sheet) {
        next = following
        sheet = nil
    }

    // MARK: Last week

    private var weekReview: WeekReview {
        WeekReview(meals: store.meals, workouts: store.workouts, checkIns: store.checkIns, weighIns: store.weighIns,
                   goals: user.goals, weekStart: WeekStart(rawValue: weekStart) ?? .monday, today: store.today,
                   us: UnitSystem.current == .us)
    }

    /// The week just finished, on the first two days of the new one, until hidden.
    @ViewBuilder private var lastWeek: some View {
        let start = WeekStart(rawValue: weekStart) ?? .monday
        if WeekReview.showsOnToday(today: store.today, weekStart: start) {
            let review = weekReview
            if review.isWorthShowing && hiddenWeek != review.start.rawValue {
                WeekReviewCard(review: review, onOpen: { sheet = .week }) {
                    withAnimation(.nfBase) { hiddenWeek = review.start.rawValue }
                }
                .transition(.nfArrive)
            }
        }
    }

    // MARK: Helpers

    /// "Slept 7 h · energy OK · sore legs", from the check-in.
    private func recoverFacts(_ checkIn: CheckIn) -> String {
        let sore = checkIn.soreAreas.map { $0.isEmpty ? "nothing sore" : "sore " + $0.map(\.rawValue).joined(separator: ", ") }
        return ["Slept \(checkIn.sleepHours.fieldText) h", "energy \(EnergyChoice(rating: checkIn.energy).spoken)", sore]
            .compactMap { $0 }.joined(separator: ", ")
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

