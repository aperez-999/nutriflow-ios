import Foundation
import Observation

/// Saved plans and the exercise library. Plans are on the account, so a plan made by the coach
/// on the website is here too, and logging a session here marks it done there.
@Observable
final class LibraryStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Newest first.
    private(set) var plans: [SavedPlan] = [] { didSet { cache?.save(plans, "plans") } }
    private(set) var exercises: ExerciseLibrary? { didSet { if let exercises { cache?.save(exercises, "exercises") } } }

    private let session: SessionStore
    private let cache: DiskCache?

    /// With a cache, opens on the last plans and exercises loaded.
    init(session: SessionStore, cache: DiskCache? = nil) {
        self.session = session
        self.cache = cache
        if let cache, let plans = cache.load([SavedPlan].self, "plans") {
            self.plans = plans
            exercises = cache.load(ExerciseLibrary.self, "exercises")
            phase = .loaded
        }
    }

    func plans(of kind: SavedPlan.Kind) -> [SavedPlan] {
        plans.filter { $0.kind == kind }
    }

    func load() async {
        if phase != .loaded { phase = .loading }
        do {
            async let savedPlans = session.authorized { try await $0.plans(token: $1) }
            async let library = session.authorized { try await $0.exerciseLibrary(token: $1) }
            plans = try await savedPlans.sorted { $0.generatedAt > $1.generatedAt }
            exercises = try await library
            phase = .loaded
        } catch {
            if phase != .loaded {
                phase = .failed((error as? APIError)?.message ?? APIError.genericMessage)
            }
        }
    }

    /// Saves a new plan (from the coach) and puts it first.
    func add(_ plan: SavedPlan) async throws {
        try await session.authorized { try await $0.savePlan(plan, token: $1) }
        plans.removeAll { $0.id == plan.id }
        plans.insert(plan, at: 0)
    }

    /// Removed at once, and put back if the server refuses.
    func delete(_ plan: SavedPlan) async throws {
        guard let index = plans.firstIndex(where: { $0.id == plan.id }) else { return }
        plans.remove(at: index)
        do {
            try await session.authorized { try await $0.deletePlan(id: plan.id, token: $1) }
        } catch {
            plans.insert(plan, at: min(index, plans.count))
            throw error
        }
    }

    /// Logs one session or meal of a plan for today, then marks it done on the plan.
    /// A meal's numbers come from the food search, or a typical meal of its kind. Each item is
    /// logged once, even if marking the plan fails and it's tapped again.
    func log(itemAt index: Int, of plan: SavedPlan, into today: TodayStore) async throws {
        guard plan.items.indices.contains(index), !plan.items[index].isCompleted else { return }
        let item = plan.items[index]
        let noon = DayKey(.now).storedDate()
        let once = "\(plan.id)-\(index)"

        let recordId: String
        switch plan.kind {
        case .training:
            let workout = NewWorkout(date: noon, type: item.workoutKind, workoutName: item.title,
                                     duration: Double(item.minutes), caloriesBurned: item.caloriesBurned,
                                     intensity: item.intensity)
            recordId = try await today.log(workout, once: once).id
        case .meal:
            var nutrition = item.fallbackNutrition
            let food = try? await session.api.searchFoods(item.foodName).items.first
            if let food { nutrition = food.portions.nutrition(for: food.portions.defaultPortion()) }
            var meal = NewMeal(date: noon, mealType: item.mealType, foodName: item.foodName,
                               calories: nutrition.calories.rounded(), protein: nutrition.protein.rounded(),
                               carbs: nutrition.carbs.rounded(), fats: nutrition.fats.rounded())
            meal.setExtras(from: nutrition)
            if let food { meal.setAmount(food.portions.defaultPortion(), of: food.portions) }
            recordId = try await today.log(meal, once: once).id
        }

        var updated = plan
        updated.items[index].markCompleted(recordId: recordId)
        try await session.authorized { try await $0.savePlan(updated, token: $1) }
        if let position = plans.firstIndex(where: { $0.id == plan.id }) {
            plans[position] = updated
        }
    }
}
