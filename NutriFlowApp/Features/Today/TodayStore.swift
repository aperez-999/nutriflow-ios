import Foundation
import Observation

/// The logs behind Today: loads them, and keeps them current as the user checks in, logs
/// and deletes. Every change is saved to the API first, so the website sees the same day.
@Observable
final class TodayStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    private(set) var meals: [Meal] = [] { didSet { cache?.save(meals, "meals"); revision += 1 } }
    private(set) var workouts: [Workout] = [] { didSet { cache?.save(workouts, "workouts"); revision += 1 } }
    /// Newest first.
    private(set) var checkIns: [CheckIn] = [] { didSet { cache?.save(checkIns, "checkIns"); revision += 1 } }
    /// Newest first.
    private(set) var weighIns: [WeighIn] = [] { didSet { cache?.save(weighIns, "weighIns") } }
    /// The weekly check-in; nil until it has loaded once.
    private(set) var energy: EnergyBalance?

    /// Apple Health, for the check-in and for workouts recorded elsewhere.
    let health: HealthReading?

    private let session: SessionStore
    private let cache: DiskCache?
    /// Where the outbox is kept.
    private let unsent: DiskCache?
    private let clock: () -> Date
    private var loadedAt: Date?
    /// The pending save of today's water, so quick taps send one request.
    private var waterSave: Task<Void, Never>?
    private var isImporting = false
    private var isSending = false

    /// With a cache, opens on the last logs loaded, so Today shows at once.
    init(session: SessionStore, cache: DiskCache? = nil, unsent: DiskCache? = nil, health: HealthReading? = nil, clock: @escaping () -> Date = { .now }) {
        self.session = session
        self.cache = cache
        self.unsent = unsent ?? cache
        self.health = health
        self.clock = clock
        if let cache, let meals = cache.load([Meal].self, "meals"), let workouts = cache.load([Workout].self, "workouts") {
            self.meals = meals
            self.workouts = workouts
            checkIns = cache.load([CheckIn].self, "checkIns") ?? []
            weighIns = cache.load([WeighIn].self, "weighIns") ?? []
            phase = .loaded
        }
        waterBeforeCheckIn = cache?.load(WaterBeforeCheckIn.self, "waterBeforeCheckIn")
        outbox = self.unsent?.load(Outbox.self, "outbox") ?? cache?.load(Outbox.self, "outbox") ?? Outbox()
    }

    /// Reloads when the logs are a few minutes old or the day has changed since.
    func refreshIfStale() async {
        guard let loadedAt, clock().timeIntervalSince(loadedAt) < 300, DayKey(loadedAt) == DayKey(clock()) else {
            await load()
            return
        }
    }

    /// Counts the changes the server has taken from this phone, so a reload that was already on
    /// its way when one went in knows it may be out of date.
    @ObservationIgnored private var changesSaved = 0

    /// Bumped whenever the logs change, so what's worked out from them is redone only then.
    @ObservationIgnored private var revision = 0
    @ObservationIgnored private var summaryCache: (revision: Int, goals: User.Goals, minute: Int, value: DaySummary)?
    @ObservationIgnored private var foodsCache: (revision: Int, day: DayKey, usual: [Meal], recent: [Meal], all: [Meal])?

    /// Today worked out from the logs. Several views ask on every redraw, so it's kept until the
    /// logs, the goals or the minute change.
    func summary(goals: User.Goals) -> DaySummary {
        _ = (meals, workouts, checkIns)  // Still observed, so views redraw when they change.
        let now = clock(), minute = Int(now.timeIntervalSince1970 / 60)
        if let cached = summaryCache, cached.revision == revision, cached.goals == goals, cached.minute == minute {
            return cached.value
        }
        let value = DaySummary(meals: meals, workouts: workouts, checkIns: checkIns, goals: goals, now: now)
        summaryCache = (revision, goals, minute, value)
        return value
    }

    @ObservationIgnored private var nextCache: (key: String, value: [NextMeal])?

    /// What to eat next, against today's targets and training. Kept until the logs, the goals,
    /// the hour or the training time change.
    func nextMeals(goals: User.Goals, trainingTime: SessionTime?) -> [NextMeal] {
        let summary = summary(goals: goals)
        let now = clock()
        let hour = Calendar.current.component(.hour, from: now)
        let targets = FuelTargets(goals: goals)
        let left = Nutrition(calories: max(0, Double(targets.calories) - summary.calories),
                             protein: max(0, Double(targets.protein) - summary.protein), carbs: 0, fats: 0)
        let training = NextMeal.training(workedOutToday: !summary.workouts.filter { DayKey($0.date) == today }.isEmpty,
                                         plansSession: (summary.checkIn?.minutesAvailable ?? 0) > 0,
                                         time: trainingTime, hour: hour)
        let key = "\(revision)|\(today.rawValue)|\(hour)|\(Int(left.calories))|\(Int(left.protein))|\(training)"
        if let cached = nextCache, cached.key == key { return cached.value }
        let value = NextMeal.options(meals: meals, today: today, hour: hour, left: left, training: training)
        nextCache = (key, value)
        return value
    }

    /// Whether anything was logged before today, so "what next" has something to pick from.
    var hasHistory: Bool { meals.contains { DayKey($0.date) < today } }

    @ObservationIgnored private var dayCache: (revision: Int, byDay: [DayKey: [Meal]])?

    /// Meals by the day they're on, kept until the logs change.
    private var mealsByDay: [DayKey: [Meal]] {
        _ = meals
        if let cached = dayCache, cached.revision == revision { return cached.byDay }
        let byDay = Dictionary(grouping: meals) { DayKey($0.date) }
        dayCache = (revision, byDay)
        return byDay
    }

    /// One day's meals.
    func meals(on day: DayKey) -> [Meal] { mealsByDay[day] ?? [] }
    /// Every day with food logged.
    var loggedDays: Set<DayKey> { Set(mealsByDay.keys) }

    /// The foods eaten most often, for the meal form.
    var usualFoods: [Meal] { foods().usual }
    /// The last different foods logged up to today, for the meal form.
    var recentFoods: [Meal] { foods().recent }
    /// Every different food logged, most often first: what a search finds among your own.
    var allFoods: [Meal] { foods().all }

    private func foods() -> (usual: [Meal], recent: [Meal], all: [Meal]) {
        _ = meals
        let day = DayKey(clock())
        if let cached = foodsCache, cached.revision == revision, cached.day == day { return (cached.usual, cached.recent, cached.all) }
        let all = UsualFoods.from(meals, limit: .max)
        let usual = Array(all.prefix(6))
        let recent = UsualFoods.recent(meals.filter { DayKey($0.date) <= day })
        foodsCache = (revision, day, usual, recent, all)
        return (usual, recent, all)
    }

    /// Today as a day key, for new check-ins.
    var today: DayKey { DayKey(clock()) }

    // MARK: Loading

    func load() async {
        if phase != .loaded { phase = .loading }
        await sendPending()
        do {
            var loaded = try await fetchLogs()
            // Something was saved or deleted meanwhile: read again, or it would come undone here.
            while loaded.changesSaved != changesSaved { loaded = try await fetchLogs() }
            // Anything still waiting to be sent stays on screen, in place of the server's copy if
            // it did arrive and only the answer was lost.
            let waiting = Set(outbox.items.map(\.externalId))
            self.meals = loaded.meals.filter { $0.externalId.map(waiting.contains) != true } + outbox.items.compactMap(\.shownMeal)
            self.workouts = loaded.workouts.filter { $0.externalId.map(waiting.contains) != true } + outbox.items.compactMap(\.shownWorkout)
            var days = loaded.checkIns
            for case .checkIn(let queued) in outbox.items {
                days.removeAll { $0.dayKey == queued.dayKey }
                days.append(queued)
            }
            self.checkIns = days.sorted { $0.dayKey > $1.dayKey }
            phase = .loaded
            loadedAt = clock()
            await loadWeight()
        } catch {
            // Keep showing what we have; only an empty screen turns into an error.
            if phase != .loaded {
                phase = .failed((error as? APIError)?.message ?? APIError.genericMessage)
            }
        }
    }

    private struct Logs {
        let changesSaved: Int
        let meals: [Meal]
        let workouts: [Workout]
        let checkIns: [CheckIn]
    }

    private func fetchLogs() async throws -> Logs {
        let changesSaved = changesSaved
        async let meals = session.authorized { try await $0.meals(token: $1) }
        async let workouts = session.authorized { try await $0.workouts(token: $1) }
        async let checkIns = session.authorized { try await $0.checkIns(limit: 30, token: $1) }
        return try await Logs(changesSaved: changesSaved, meals: meals, workouts: workouts, checkIns: checkIns)
    }

    // MARK: Weight

    /// Weigh-ins and the weekly check-in. Extra to the day, so a failure here never fails Today.
    func loadWeight() async {
        async let weighIns = try? session.authorized { try await $0.weighIns(token: $1) }
        async let energy = try? session.authorized { try await $0.energyBalance(token: $1) }
        let (loadedWeighIns, loadedEnergy) = await (weighIns, energy)
        if let loadedWeighIns { self.weighIns = loadedWeighIns }
        if let loadedEnergy { self.energy = loadedEnergy }
    }

    /// Today's weigh-in, if there is one.
    var todaysWeight: WeighIn? { weighIns.first { $0.dayKey == today } }
    /// The latest weigh-in, for working out calories burned.
    var latestKg: Double? { weighIns.max { $0.dayKey < $1.dayKey }?.kg }

    func saveWeight(kg: Double, on day: DayKey? = nil, fromHealth: Bool = false) async throws {
        let saved = try await session.authorized { try await $0.saveWeighIn(kg: kg, on: day ?? today, fromHealth: fromHealth, token: $1) }
        weighIns.removeAll { $0.dayKey == saved.dayKey }
        weighIns.append(saved)
        weighIns.sort { $0.dayKey > $1.dayKey }
        // Profile's weight follows the latest weigh-in, so the two never disagree.
        if weighIns.first == saved, var body = session.session?.user.body, body.weightKg != saved.kg {
            body.weightKg = saved.kg
            try? await session.updateBody(body)
        }
        energy = (try? await session.authorized { try await $0.energyBalance(token: $1) }) ?? energy
    }

    // MARK: Reminders

    /// Re-plans the reminders from today's logs and the settings on this phone, with none for
    /// what is already done today.
    func planReminders() async {
        let now = clock()
        let rhythm = Rhythm(meals: meals, workouts: workouts, checkIns: checkIns, today: DayKey(now))
        let plan = ReminderPlan(settings: Reminders.settings(), rhythm: rhythm,
                                checkedInToday: checkIns.contains { $0.dayKey == DayKey(now) }, now: now)
        await Reminders.apply(plan)
        if rhythm.activeDays.contains(DayKey(now)) { await Reminders.clearDelivered() }
    }

    // MARK: Apple Health

    /// Logs the workouts Apple Health recorded since the last import (a run tracked on a
    /// watch, a class in another app), so they count toward recovery and the week without
    /// being typed in. Stops at the first one the server refuses and tries again next time.
    func importFromHealth() async {
        guard let health, !isImporting, phase == .loaded else { return }
        isImporting = true
        defer { isImporting = false }
        guard let found = try? await health.newWorkouts(after: cache?.load(Data.self, "healthAnchor")) else { return }
        for workout in found.workouts where !workouts.contains(where: { $0.externalId == workout.externalId }) {
            guard let saved = try? await session.authorized({ try await $0.logWorkout(workout.newWorkout, token: $1) }) else {
                return
            }
            // The server answers with the one it already has if another device imported it first.
            place(saved)
        }
        if let anchor = found.anchor {
            cache?.save(anchor, "healthAnchor")
        }
    }

    // MARK: Changes

    func save(_ checkIn: CheckIn) async throws {
        let saved: CheckIn
        do {
            saved = try await send(checkIn)
        } catch let error as APIError where error.isTemporary {
            wait(toSend: .checkIn(checkIn))
            Toaster.shared.noteQueued()
            saved = checkIn
        }
        if saved.dayKey == waterBeforeCheckIn?.day { waterBeforeCheckIn = nil }
        checkIns.removeAll { $0.dayKey == saved.dayKey }
        checkIns.insert(saved, at: 0)
        checkIns.sort { $0.dayKey > $1.dayKey }
    }

    /// Sent, so an older one for the same day no longer waits to go over it.
    private func send(_ checkIn: CheckIn) async throws -> CheckIn {
        let saved = try await session.authorized { try await $0.saveCheckIn(checkIn, token: $1) }
        outbox.items.removeAll { $0.id == Outbox.Item.checkIn(checkIn).id }
        changesSaved += 1
        return saved
    }

    /// The one-tap check-in: how they feel, and nothing more asked. Sleep comes from Apple Health
    /// when it's connected, otherwise from the last check-in; nothing is sore and the time to
    /// train isn't said. The full check-in can add the rest.
    func quickCheckIn(_ energy: EnergyChoice) async throws {
        var checkIn = CheckIn.starting(on: today)
        checkIn.energy = energy.rating
        checkIn.waterCups = waterToday
        checkIn.minutesAvailable = nil
        if let last = checkIns.first(where: { $0.dayKey < today }) { checkIn.sleepHours = last.sleepHours }
        if let health {
            let signals = await health.signals(now: clock())
            if !signals.isEmpty { checkIn = signals.applied(to: checkIn, keepingSleep: false) }
        }
        try await save(checkIn)
    }

    /// The time there is to train, added to today's check-in once how you feel is in. It makes
    /// today's plan.
    func setTimeToTrain(_ time: TrainingTime) async throws {
        guard var checkIn = checkIns.first(where: { $0.dayKey == today }) else { return }
        checkIn.minutesAvailable = time.rawValue
        try await save(checkIn)
    }

    /// Water drunk before today's check-in, kept on this phone (a check-in needs sleep and
    /// energy too); it goes into the check-in when there is one.
    private(set) var waterBeforeCheckIn: WaterBeforeCheckIn? { didSet { cache?.save(waterBeforeCheckIn, "waterBeforeCheckIn") } }

    /// Today's cups: the check-in's, or those kept on the phone before it.
    var waterToday: Int {
        if let checkIn = checkIns.first(where: { $0.dayKey == today }) { return checkIn.waterCups }
        return waterBeforeCheckIn.flatMap { $0.day == today ? $0.cups : nil } ?? 0
    }

    /// Today's water, changed at once and saved after a short pause, so tapping the bottle a few
    /// times sends one request. Before the check-in it stays on this phone.
    func setWater(cups: Int) {
        let cups = min(max(cups, 0), 20)
        guard let index = checkIns.firstIndex(where: { $0.dayKey == today }) else {
            waterBeforeCheckIn = WaterBeforeCheckIn(day: today, cups: cups)
            return
        }
        let before = checkIns[index]
        checkIns[index].waterCups = cups
        let checkIn = checkIns[index]
        waterSave?.cancel()
        waterSave = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled, let self else { return }
            do {
                _ = try await self.send(checkIn)
                // A reload meanwhile may have brought back the cups from before.
                if !Task.isCancelled, let now = self.checkIns.firstIndex(where: { $0.dayKey == checkIn.dayKey }) {
                    self.checkIns[now].waterCups = checkIn.waterCups
                }
            } catch {
                // Another tap took over: that one saves, and the cups on screen are its.
                guard !Task.isCancelled else { return }
                if (error as? APIError)?.isTemporary == true { return self.wait(toSend: .checkIn(checkIn)) }
                if let now = self.checkIns.firstIndex(where: { $0.dayKey == before.dayKey }) { self.checkIns[now].waterCups = before.waterCups }
            }
        }
    }

    /// Logs a food once: it goes with an id of its own, so when the answer is lost and it's sent
    /// again, the server finds the one it has. `once` names something that is only ever logged
    /// one time, such as a plan's meal.
    @discardableResult
    func log(_ meal: NewMeal, once name: String? = nil) async throws -> Meal {
        let item = Outbox.Item.meal(id: Outbox.newID(name), meal)
        if let waiting = outbox.items.first(where: { $0.id == item.id })?.shownMeal { return waiting }
        do {
            let saved = try await send(item.sentMeal!)
            place(saved)
            return saved
        } catch let error as APIError where error.isTemporary {
            // No signal or no answer: it shows now and is sent when there's a connection.
            wait(toSend: item)
            Toaster.shared.noteQueued()
            let shown = item.shownMeal!
            meals.append(shown)
            return shown
        }
    }

    @discardableResult
    func log(_ workout: NewWorkout, once name: String? = nil) async throws -> Workout {
        let item = Outbox.Item.workout(id: Outbox.newID(name), workout)
        if let waiting = outbox.items.first(where: { $0.id == item.id })?.shownWorkout { return waiting }
        do {
            let saved = try await send(item.sentWorkout!)
            place(saved)
            return saved
        } catch let error as APIError where error.isTemporary {
            wait(toSend: item)
            Toaster.shared.noteQueued()
            let shown = item.shownWorkout!
            workouts.append(shown)
            return shown
        }
    }

    private func send(_ meal: NewMeal) async throws -> Meal {
        try await session.authorized { try await $0.logMeal(meal, token: $1) }
    }

    private func send(_ workout: NewWorkout) async throws -> Workout {
        try await session.authorized { try await $0.logWorkout(workout, token: $1) }
    }

    /// Puts what the server saved on screen once: over its stand-in, or over itself when a
    /// reload brought it first.
    private func place(_ saved: Meal, over id: String? = nil) {
        changesSaved += 1
        meals = Self.placing(saved, over: id, in: meals)
    }

    private func place(_ saved: Workout, over id: String? = nil) {
        changesSaved += 1
        workouts = Self.placing(saved, over: id, in: workouts)
    }

    private static func placing<Log: Identifiable<String>>(_ saved: Log, over id: String?, in logs: [Log]) -> [Log] {
        let index = logs.firstIndex { $0.id == saved.id || $0.id == id } ?? logs.count
        var logs = logs.filter { $0.id != saved.id && $0.id != id }
        logs.insert(saved, at: min(index, logs.count))
        return logs
    }

    /// Where a food is now. A screen opened on a stand-in still finds it once it was sent.
    private func index(of meal: Meal) -> Int? {
        meals.firstIndex { $0.id == meal.id } ?? meals.firstIndex { $0.externalId == meal.id }
    }

    private func index(of workout: Workout) -> Int? {
        workouts.firstIndex { $0.id == workout.id } ?? workouts.firstIndex { $0.externalId == workout.id }
    }

    // MARK: Offline

    /// What was logged without a connection, waiting to be sent, oldest first.
    private(set) var outbox = Outbox() { didSet { unsent?.save(outbox, "outbox") } }

    var pendingCount: Int { outbox.items.count }

    /// Kept until it can go; of a day's check-ins, only the latest. When the phone is back online
    /// or the app is opened it's sent, and once shortly, for a connection that only dropped a moment.
    private func wait(toSend item: Outbox.Item) {
        outbox.items.removeAll { $0.id == item.id }
        outbox.items.append(item)
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            await self?.sendPending()
        }
    }

    /// Sends what was logged offline, in order, stopping at the first that still can't go.
    /// Each one sent takes the place of its stand-in on screen.
    func sendPending() async {
        guard !isSending, !outbox.items.isEmpty else { return }
        isSending = true
        defer { isSending = false }
        while let item = outbox.items.first {
            do {
                switch item {
                case .meal(let id, _):
                    let saved = try await send(item.sentMeal!)
                    // It may have been changed or deleted here since, and the server answers with
                    // the first one it got.
                    let now = outbox.items.first { $0.id == id }
                    outbox.items.removeAll { $0.id == id }
                    place(saved, over: id)
                    if let shown = now?.shownMeal {
                        let change = MealChange(to: shown)
                        if change.applied(to: saved) != saved { try? await update(saved, with: change) }
                    } else {
                        try? await delete(saved)
                    }
                case .workout(let id, _):
                    let saved = try await send(item.sentWorkout!)
                    let now = outbox.items.first { $0.id == id }
                    outbox.items.removeAll { $0.id == id }
                    place(saved, over: id)
                    if let shown = now?.shownWorkout {
                        let change = WorkoutChange(to: shown)
                        if change.applied(to: saved) != saved { try? await update(saved, with: change) }
                    } else {
                        try? await delete(saved)
                    }
                case .checkIn(let checkIn):
                    let saved = try await session.authorized { try await $0.saveCheckIn(checkIn, token: $1) }
                    changesSaved += 1
                    // A newer one for the day, made meanwhile, stays and goes next.
                    guard outbox.items.contains(item) else { continue }
                    outbox.items.removeAll { $0 == item }
                    checkIns.removeAll { $0.dayKey == saved.dayKey }
                    checkIns.append(saved)
                    checkIns.sort { $0.dayKey > $1.dayKey }
                }
            } catch let error as APIError where !error.isRefusal {
                return
            } catch {
                // Refused for good (it no longer fits): drop it rather than block the rest.
                outbox.items.removeAll { $0.id == item.id }
                if case .meal(let id, _) = item { meals.removeAll { $0.id == id } }
                if case .workout(let id, _) = item { workouts.removeAll { $0.id == id } }
            }
        }
    }

    /// Removed at once, and put back if the server refuses.
    func delete(_ meal: Meal) async throws {
        guard let index = index(of: meal) else { return }
        let meal = meals.remove(at: index)
        if Outbox.isPending(meal.id) {
            outbox.items.removeAll { $0.id == meal.id }
            return
        }
        do {
            try await deleting { try await $0.deleteMeal(id: meal.id, token: $1) }
            meals.removeAll { $0.id == meal.id }
        } catch {
            if !meals.contains(where: { $0.id == meal.id }) { meals.insert(meal, at: min(index, meals.count)) }
            throw error
        }
    }

    /// Runs a delete; something already gone (deleted on the website) counts as deleted.
    private func deleting(_ call: (APIClient, String) async throws -> Void) async throws {
        do {
            try await session.authorized(call)
        } catch APIError.server(status: 404, _) {}
        changesSaved += 1
    }

    /// Today's plan, once the check-in has made one: the same on Today and in Coach. Takes the
    /// summary the caller already has, so it isn't worked out twice.
    func dayPlan(_ summary: DaySummary) -> DayPlan? {
        guard let checkIn = summary.checkIn, checkIn.minutesAvailable != nil else { return nil }
        return plan(for: checkIn, level: summary.readiness.level)
    }

    /// The plan a check-in makes, with today's choice if one was made: also the check-in's preview.
    func plan(for checkIn: CheckIn, level: Readiness.Level) -> DayPlan {
        plan(for: checkIn, level: level, choice: planChoice)
    }

    func plan(for checkIn: CheckIn, level: Readiness.Level, choice: PlanChoice?) -> DayPlan {
        DayPlan.make(checkIn: checkIn, level: level, history: workouts, program: program,
                     choice: choice, now: clock())
    }

    /// What Train leads with today, from the newest training plan, today's check-in or the split.
    func trainingToday(plan: SavedPlan?, goals: User.Goals, weekStart: WeekStart) -> TrainingToday {
        let summary = summary(goals: goals)
        return TrainingToday.make(workouts: workouts.filter { $0.date <= clock() }, plan: plan, dayPlan: dayPlan(summary),
                                  program: program, weeklyGoal: goals.weeklyWorkouts, weekStart: weekStart, now: clock())
    }

    /// The split set in Coaching style; nil reads it from the workouts.
    private var program: SplitProgram? {
        session.user?.coachStyle.split.flatMap(SplitProgram.init(rawValue:))
    }

    /// What today was set to on Today in place of the plan's pick, kept on this phone for the day.
    private(set) var planChoice: PlanChoice? = TodayStore.storedChoice()

    static let planChoiceKey = "plan.choice"

    func choose(_ choice: PlanChoice?) {
        planChoice = choice
        if let choice {
            UserDefaults.standard.set("\(today.rawValue)|\(choice.rawValue)", forKey: Self.planChoiceKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.planChoiceKey)
        }
    }

    /// Today's choice; one kept from another day doesn't count.
    private static func storedChoice(now: Date = .now) -> PlanChoice? {
        let parts = (UserDefaults.standard.string(forKey: planChoiceKey) ?? "").split(separator: "|", maxSplits: 1)
        guard parts.count == 2, String(parts[0]) == DayKey(now).rawValue else { return nil }
        return PlanChoice(rawValue: String(parts[1]))
    }

    /// Changed at once, and put back if the server refuses.
    func update(_ meal: Meal, with change: MealChange) async throws {
        guard let index = index(of: meal) else { return }
        let before = meals[index], id = before.id
        meals[index] = change.applied(to: before)
        // Not sent yet: the change goes into what will be sent.
        if Outbox.isPending(id) {
            outbox.update(id, to: meals[index])
            return
        }
        do {
            let saved = try await session.authorized { try await $0.updateMeal(id: id, change: change, token: $1) }
            changesSaved += 1
            if let now = meals.firstIndex(where: { $0.id == id }) { meals[now] = saved }
        } catch {
            if let now = meals.firstIndex(where: { $0.id == id }) { meals[now] = before }
            throw error
        }
    }

    /// Moves foods to another meal of their day. They move on screen at once; any the server
    /// refuses go back.
    func move(_ moving: [Meal], to kind: Meal.Kind) async throws {
        let change = MealChange(mealType: kind)
        let before = moving.compactMap { index(of: $0).map { meals[$0] } }.filter { $0.mealType != kind }
        for meal in before {
            guard let index = index(of: meal) else { continue }
            meals[index] = change.applied(to: meal)
            if Outbox.isPending(meal.id) { outbox.update(meal.id, to: meals[index]) }
        }
        var failure: (any Error)?
        for meal in before where !Outbox.isPending(meal.id) {
            do {
                let saved = try await session.authorized { try await $0.updateMeal(id: meal.id, change: change, token: $1) }
                changesSaved += 1
                if let index = meals.firstIndex(where: { $0.id == meal.id }) { meals[index] = saved }
            } catch {
                if let index = meals.firstIndex(where: { $0.id == meal.id }) { meals[index] = meal }
                failure = failure ?? error
            }
        }
        if let failure { throw failure }
    }

    /// Deletes several foods; any the server refuses stay.
    func delete(_ removing: [Meal]) async throws {
        var failure: (any Error)?
        for meal in removing {
            do { try await delete(meal) } catch { failure = failure ?? error }
        }
        if let failure { throw failure }
    }

    func delete(_ workout: Workout) async throws {
        guard let index = index(of: workout) else { return }
        let workout = workouts.remove(at: index)
        if Outbox.isPending(workout.id) {
            outbox.items.removeAll { $0.id == workout.id }
            return
        }
        do {
            try await deleting { try await $0.deleteWorkout(id: workout.id, token: $1) }
            workouts.removeAll { $0.id == workout.id }
        } catch {
            if !workouts.contains(where: { $0.id == workout.id }) { workouts.insert(workout, at: min(index, workouts.count)) }
            throw error
        }
    }

    func update(_ workout: Workout, with change: WorkoutChange) async throws {
        guard let index = index(of: workout) else { return }
        let before = workouts[index], id = before.id
        workouts[index] = change.applied(to: before)
        if Outbox.isPending(id) {
            outbox.update(id, to: workouts[index])
            return
        }
        do {
            let saved = try await session.authorized { try await $0.updateWorkout(id: id, change: change, token: $1) }
            changesSaved += 1
            if let now = workouts.firstIndex(where: { $0.id == id }) { workouts[now] = saved }
        } catch {
            if let now = workouts.firstIndex(where: { $0.id == id }) { workouts[now] = before }
            throw error
        }
    }

    /// Removes a day's weigh-in; it comes back if the server refuses.
    func deleteWeight(on day: DayKey) async throws {
        guard let index = weighIns.firstIndex(where: { $0.dayKey == day }) else { return }
        let removed = weighIns.remove(at: index)
        do {
            try await session.authorized { try await $0.deleteWeighIn(on: day, token: $1) }
            energy = (try? await session.authorized { try await $0.energyBalance(token: $1) }) ?? energy
        } catch {
            weighIns.insert(removed, at: min(index, weighIns.count))
            throw error
        }
    }

    func updateGoals(_ goals: User.Goals) async throws {
        let user = try await session.authorized { try await $0.updateGoals(goals, token: $1) }
        session.update(user)
    }
}

/// Cups of water drunk on a day before its check-in.
struct WaterBeforeCheckIn: Codable, Equatable {
    let day: DayKey
    let cups: Int
}

/// Logs made without a connection, kept on this phone until they can be sent.
struct Outbox: Codable, Equatable {
    enum Item: Codable, Equatable {
        case meal(id: String, NewMeal)
        case workout(id: String, NewWorkout)
        case checkIn(CheckIn)

        var id: String {
            switch self {
            case .meal(let id, _), .workout(let id, _): id
            case .checkIn(let checkIn): "checkin-\(checkIn.dayKey)"
            }
        }

        /// The id the server keeps it under: Apple Health's for a workout from there.
        var externalId: String {
            if case .workout(let id, let workout) = self { workout.externalId ?? id } else { id }
        }

        /// What goes to the server, with its id.
        var sentMeal: NewMeal? {
            guard case .meal(_, var meal) = self else { return nil }
            meal.externalId = externalId
            return meal
        }

        var sentWorkout: NewWorkout? {
            guard case .workout(_, var workout) = self else { return nil }
            workout.externalId = externalId
            return workout
        }

        /// How a waiting meal shows in the diary until it's sent.
        var shownMeal: Meal? {
            guard case .meal(let id, let meal) = self else { return nil }
            return Meal(id: id, date: meal.date, mealType: meal.mealType, foodName: meal.foodName, calories: meal.calories,
                        protein: meal.protein, carbs: meal.carbs, fats: meal.fats, fiber: meal.fiber, sugar: meal.sugar,
                        sodium: meal.sodium, grams: meal.grams, unit: meal.unit, portion: meal.portion, externalId: externalId)
        }

        var shownWorkout: Workout? {
            guard case .workout(let id, let workout) = self else { return nil }
            return Workout(id: id, date: workout.date, type: workout.type, workoutName: workout.workoutName,
                           duration: workout.duration, caloriesBurned: workout.caloriesBurned, intensity: workout.intensity,
                           externalId: externalId, activity: workout.activity, speedKmh: workout.speedKmh, inclinePercent: workout.inclinePercent,
                           exercises: workout.exercises, calorieSource: workout.calorieSource)
        }
    }

    var items: [Item] = []

    static func newID(_ name: String? = nil) -> String { "pending-\(name ?? UUID().uuidString)" }
    static func isPending(_ id: String) -> Bool { id.hasPrefix("pending-") }

    /// A waiting meal changed before it was sent.
    mutating func update(_ id: String, to meal: Meal) {
        guard let index = items.firstIndex(where: { $0.id == id }), case .meal(_, var waiting) = items[index] else { return }
        waiting.mealType = meal.mealType
        waiting.foodName = meal.foodName
        waiting.calories = meal.calories
        waiting.protein = meal.protein
        waiting.carbs = meal.carbs
        waiting.fats = meal.fats
        waiting.fiber = meal.fiber
        waiting.sugar = meal.sugar
        waiting.sodium = meal.sodium
        waiting.grams = meal.grams
        waiting.unit = meal.unit
        waiting.portion = meal.portion
        items[index] = .meal(id: id, waiting)
    }

    mutating func update(_ id: String, to workout: Workout) {
        guard let index = items.firstIndex(where: { $0.id == id }), case .workout(_, var waiting) = items[index] else { return }
        waiting.date = workout.date
        waiting.workoutName = workout.workoutName ?? ""
        waiting.type = workout.type
        waiting.duration = workout.duration
        waiting.caloriesBurned = workout.caloriesBurned
        waiting.intensity = workout.intensity ?? .medium
        waiting.exercises = workout.exercises
        waiting.calorieSource = workout.calorieSource
        items[index] = .workout(id: id, waiting)
    }
}
