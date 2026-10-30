import Foundation

/// An exercise from the library, with the muscles it trains and how to do it well.
struct LibraryExercise: Codable, Identifiable, Hashable {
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

struct ExerciseLibrary: Codable, Equatable {
    struct Filters: Codable, Equatable {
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

extension ExerciseLibrary {
    /// The library exercise a name refers to ("Barbell bench press", "Squats 4x8", "Monday: deadlift"),
    /// or nil when nothing fits: the exact name first, then the one sharing the most words.
    func exercise(named name: String) -> LibraryExercise? {
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter }).map { word in
                word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : String(word)
            }.filter { $0.count > 2 })
        }
        let wanted = words(name)
        guard !wanted.isEmpty else { return nil }
        if let exact = exercises.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) { return exact }
        var best: (exercise: LibraryExercise, shared: Int, size: Int)?
        for exercise in exercises {
            let own = words(exercise.name)
            let shared = own.intersection(wanted).count
            // Everything typed is in its name, or at least half of its name was typed.
            guard shared > 0, shared == wanted.count || shared * 2 >= own.count else { continue }
            if let current = best, current.shared > shared || (current.shared == shared && current.size <= own.count) { continue }
            best = (exercise, shared, own.count)
        }
        return best?.exercise
    }

    /// How hard each muscle is worked by these exercises: a main muscle counts 1, a helping one ½,
    /// scaled so the most-worked is 1. Also how many of them work each muscle as a main one.
    func muscleLoad(for names: [String]) -> (levels: [String: Double], exercises: [String: Int]) {
        var load: [String: Double] = [:]
        var counts: [String: Int] = [:]
        for name in names {
            guard let exercise = exercise(named: name) else { continue }
            exercise.primary.forEach { load[$0, default: 0] += 1; counts[$0, default: 0] += 1 }
            exercise.secondary.forEach { load[$0, default: 0] += 0.5 }
        }
        let top = load.values.max() ?? 1
        return (load.mapValues { $0 / top }, counts)
    }
}
