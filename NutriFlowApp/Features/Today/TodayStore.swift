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
    private(set) var meals: [Meal] = [] { didSet { cache?.save(meals, "meals") } }
    private(set) var workouts: [Workout] = [] { didSet { cache?.save(workouts, "workouts") } }
    /// Newest first.
    private(set) var checkIns: [CheckIn] = [] { didSet { cache?.save(checkIns, "checkIns") } }
    /// Newest first.
    private(set) var weighIns: [WeighIn] = [] { didSet { cache?.save(weighIns, "weighIns") } }
    /// The weekly check-in; nil until it has loaded once.
    private(set) var energy: EnergyBalance?

    /// Apple Health, for the check-in and for workouts recorded elsewhere.
    let health: HealthReading?

    private let session: SessionStore
    private let cache: DiskCache?
    private let clock: () -> Date
    private var loadedAt: Date?
    private var isImporting = false

    /// With a cache, opens on the last logs loaded, so Today shows at once.
    init(session: SessionStore, cache: DiskCache? = nil, health: HealthReading? = nil, clock: @escaping () -> Date = { .now }) {
        self.session = session
        self.cache = cache
        self.health = health
        self.clock = clock
        if let cache, let meals = cache.load([Meal].self, "meals"), let workouts = cache.load([Workout].self, "workouts") {
            self.meals = meals
            self.workouts = workouts
            checkIns = cache.load([CheckIn].self, "checkIns") ?? []
            weighIns = cache.load([WeighIn].self, "weighIns") ?? []
            phase = .loaded
        }
    }

    /// Reloads when the logs are a few minutes old or the day has changed since.
    func refreshIfStale() async {
        guard let loadedAt, clock().timeIntervalSince(loadedAt) < 300, DayKey(loadedAt) == DayKey(clock()) else {
            await load()
            return
        }
    }

    func summary(goals: User.Goals) -> DaySummary {
        DaySummary(meals: meals, workouts: workouts, checkIns: checkIns, goals: goals, now: clock())
    }

    /// Today as a day key, for new check-ins.
    var today: DayKey { DayKey(clock()) }

    // MARK: Loading

    func load() async {
        if phase != .loaded { phase = .loading }
        do {
            async let meals = session.authorized { try await $0.meals(token: $1) }
            async let workouts = session.authorized { try await $0.workouts(token: $1) }
            async let checkIns = session.authorized { try await $0.checkIns(limit: 30, token: $1) }
            (self.meals, self.workouts, self.checkIns) = try await (meals, workouts, checkIns)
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

    func saveWeight(kg: Double, on day: DayKey? = nil, fromHealth: Bool = false) async throws {
        let saved = try await session.authorized { try await $0.saveWeighIn(kg: kg, on: day ?? today, fromHealth: fromHealth, token: $1) }
        weighIns.removeAll { $0.dayKey == saved.dayKey }
        weighIns.append(saved)
        weighIns.sort { $0.dayKey > $1.dayKey }
        energy = (try? await session.authorized { try await $0.energyBalance(token: $1) }) ?? energy
    }

    // MARK: Reminders

    /// Re-plans the reminders from today's logs and the settings on this phone: a streak
    /// reminder that knows the streak, and none for what is already done today.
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
            if !workouts.contains(where: { $0.id == saved.id }) {
                workouts.append(saved)
            }
        }
        if let anchor = found.anchor {
            cache?.save(anchor, "healthAnchor")
        }
    }

    // MARK: Changes

    func save(_ checkIn: CheckIn) async throws {
        let saved = try await session.authorized { try await $0.saveCheckIn(checkIn, token: $1) }
        checkIns.removeAll { $0.dayKey == saved.dayKey }
        checkIns.insert(saved, at: 0)
        checkIns.sort { $0.dayKey > $1.dayKey }
    }

    @discardableResult
    func log(_ meal: NewMeal) async throws -> Meal {
        let saved = try await session.authorized { try await $0.logMeal(meal, token: $1) }
        meals.append(saved)
        return saved
    }

    @discardableResult
    func log(_ workout: NewWorkout) async throws -> Workout {
        let saved = try await session.authorized { try await $0.logWorkout(workout, token: $1) }
        workouts.append(saved)
        return saved
    }

    /// Removed at once, and put back if the server refuses.
    func delete(_ meal: Meal) async throws {
        guard let index = meals.firstIndex(of: meal) else { return }
        meals.remove(at: index)
        do {
            try await session.authorized { try await $0.deleteMeal(id: meal.id, token: $1) }
        } catch {
            meals.insert(meal, at: min(index, meals.count))
            throw error
        }
    }

    /// Today's plan, once the check-in has made one: the same on Today and in Coach.
    func dayPlan(goals: User.Goals) -> DayPlan? {
        let summary = summary(goals: goals)
        guard let checkIn = summary.checkIn, checkIn.minutesAvailable != nil else { return nil }
        return DayPlan.make(checkIn: checkIn, level: summary.readiness.level, goals: goals, lastWorkout: lastWorkoutBeforeToday)
    }

    /// What was trained last, before today, so the plan turns to something else.
    var lastWorkoutBeforeToday: String? {
        workouts.filter { DayKey($0.date) < today }.max { $0.date < $1.date }?.workoutName
    }

    /// Changed at once, and put back if the server refuses.
    func update(_ meal: Meal, with change: MealChange) async throws {
        guard let index = meals.firstIndex(where: { $0.id == meal.id }) else { return }
        let before = meals[index]
        meals[index] = change.applied(to: before)
        do {
            let saved = try await session.authorized { try await $0.updateMeal(id: meal.id, change: change, token: $1) }
            if let now = meals.firstIndex(where: { $0.id == meal.id }) { meals[now] = saved }
        } catch {
            if let now = meals.firstIndex(where: { $0.id == meal.id }) { meals[now] = before }
            throw error
        }
    }

    /// Moves foods to another meal of their day. They move on screen at once; any the server
    /// refuses go back.
    func move(_ moving: [Meal], to kind: Meal.Kind) async throws {
        let change = MealChange(mealType: kind)
        let before = moving.filter { $0.mealType != kind }
        for meal in before {
            if let index = meals.firstIndex(where: { $0.id == meal.id }) { meals[index] = change.applied(to: meal) }
        }
        var failure: (any Error)?
        for meal in before {
            do {
                let saved = try await session.authorized { try await $0.updateMeal(id: meal.id, change: change, token: $1) }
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
        guard let index = workouts.firstIndex(of: workout) else { return }
        workouts.remove(at: index)
        do {
            try await session.authorized { try await $0.deleteWorkout(id: workout.id, token: $1) }
        } catch {
            workouts.insert(workout, at: min(index, workouts.count))
            throw error
        }
    }

    func updateGoals(_ goals: User.Goals) async throws {
        let user = try await session.authorized { try await $0.updateGoals(goals, token: $1) }
        session.update(user)
    }
}
