import Foundation

/// An exercise from the library, with the muscles it trains and how to do it well.
struct LibraryExercise: Decodable, Identifiable, Hashable {
    let slug: String
    let name: String
    let muscleGroup: String
    let equipment: String
    let difficulty: String
    /// Muscle ids, e.g. "chest", "quads".
    let primary: [String]
    let secondary: [String]
    let summary: String
    let cues: [String]
    let videoUrl: String?

    var id: String { slug }
}

struct ExerciseLibrary: Decodable, Equatable {
    struct Filters: Decodable, Equatable {
        let muscleGroups: [String]
        let equipment: [String]
        let difficulty: [String]
    }

    let exercises: [LibraryExercise]
    let filters: Filters
}

/// Plans as the server lists them: training plans name their items `workouts`, meal plans `meals`.
private struct PlansResponse: Decodable {
    struct Plan: Decodable {
        let id: String
        let title: String
        let generatedAt: Date
        let calories: Double?
        let workouts: [[String: JSONValue]]?
        let meals: [[String: JSONValue]]?
    }

    let plans: [Plan]
    let mealPlans: [Plan]
}

extension APIClient {
    /// Training plans and meal plans, newest first.
    func plans(token: String) async throws -> [SavedPlan] {
        let response: PlansResponse = try await send("GET", "api/plans", token: token)
        let convert = { (plan: PlansResponse.Plan, kind: SavedPlan.Kind) in
            SavedPlan(id: plan.id, kind: kind, title: plan.title, calories: plan.calories, generatedAt: plan.generatedAt,
                      items: (kind == .training ? plan.workouts : plan.meals)?.map(PlanItem.init(fields:)) ?? [])
        }
        return response.plans.map { convert($0, .training) } + response.mealPlans.map { convert($0, .meal) }
    }

    /// Creates or replaces a plan.
    func savePlan(_ plan: SavedPlan, token: String) async throws {
        struct Body: Encodable {
            let kind: SavedPlan.Kind
            let title: String
            let calories: Double?
            let generatedAt: Date
            let items: [[String: JSONValue]]
        }
        let body = Body(kind: plan.kind, title: plan.title, calories: plan.calories,
                        generatedAt: plan.generatedAt, items: plan.items.map(\.fields))
        let _: EmptyResponse = try await send("PUT", "api/plans/\(plan.id)", body: body, token: token)
    }

    func deletePlan(id: String, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/plans/\(id)", token: token)
    }

    func exerciseLibrary(token: String) async throws -> ExerciseLibrary {
        try await send("GET", "api/exercises", token: token)
    }
}
