import Foundation

/// A response whose body the app doesn't need (deletes answer `{ message }`).
struct EmptyResponse: Decodable {
    init(from decoder: any Decoder) {}
}

extension APIClient {
    func meals(token: String) async throws -> [Meal] {
        try await send("GET", "api/diets", token: token)
    }

    func logMeal(_ meal: NewMeal, token: String) async throws -> Meal {
        try await send("POST", "api/diets", body: meal, token: token)
    }

    func updateMeal(id: String, change: MealChange, token: String) async throws -> Meal {
        try await send("PUT", "api/diets/\(id)", body: change, token: token)
    }

    func deleteMeal(id: String, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/diets/\(id)", token: token)
    }

    func workouts(token: String) async throws -> [Workout] {
        try await send("GET", "api/workouts", token: token)
    }

    func logWorkout(_ workout: NewWorkout, token: String) async throws -> Workout {
        try await send("POST", "api/workouts", body: workout, token: token)
    }

    func deleteWorkout(id: String, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/workouts/\(id)", token: token)
    }

    /// Newest first.
    func checkIns(limit: Int = 30, token: String) async throws -> [CheckIn] {
        try await send("GET", "api/checkins", query: [URLQueryItem(name: "limit", value: String(limit))], token: token)
    }

    /// Newest first.
    func weighIns(days: Int = 60, token: String) async throws -> [WeighIn] {
        try await send("GET", "api/weights", query: [URLQueryItem(name: "days", value: String(days))], token: token)
    }

    func saveWeighIn(kg: Double, on day: DayKey, fromHealth: Bool, token: String) async throws -> WeighIn {
        struct Body: Encodable { let kg: Double; let source: String }
        return try await send("PUT", "api/weights/\(day)", body: Body(kg: kg, source: fromHealth ? "health" : "manual"), token: token)
    }

    func updateWorkout(id: String, change: WorkoutChange, token: String) async throws -> Workout {
        try await send("PUT", "api/workouts/\(id)", body: change, token: token)
    }

    func deleteWeighIn(on day: DayKey, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/weights/\(day)", token: token)
    }

    /// The weekly check-in, counted in this phone's time zone.
    func energyBalance(token: String) async throws -> EnergyBalance {
        try await send("GET", "api/weights/energy", query: [URLQueryItem(name: "timeZone", value: TimeZone.current.identifier)], token: token)
    }

    /// Creates or replaces the check-in for its day.
    func saveCheckIn(_ checkIn: CheckIn, token: String) async throws -> CheckIn {
        try await send("PUT", "api/checkins/\(checkIn.dayKey)", body: checkIn.body, token: token)
    }
}
