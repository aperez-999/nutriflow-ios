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

    /// Creates or replaces the check-in for its day.
    func saveCheckIn(_ checkIn: CheckIn, token: String) async throws -> CheckIn {
        try await send("PUT", "api/checkins/\(checkIn.dayKey)", body: checkIn.body, token: token)
    }
}
