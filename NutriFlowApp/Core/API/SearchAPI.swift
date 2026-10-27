import Foundation

/// A food from the USDA search, with nutrition per serving.
struct FoodResult: Decodable, Identifiable, Equatable {
    struct Nutrition: Decodable, Equatable {
        let calories: Double
        let protein: Double
        let carbs: Double
        let fats: Double
    }

    let fdcId: Int?
    let description: String
    let brandOwner: String?
    let nutrition: Nutrition
    let servingSize: Double?
    let servingSizeUnit: String?

    var id: String { fdcId.map(String.init) ?? description }

    /// USDA writes branded foods in capitals; show them in title case.
    var displayName: String {
        description == description.uppercased() ? description.capitalized : description
    }
}

/// An exercise from the API Ninjas search, with an estimate of calories per minute.
struct ExerciseResult: Decodable, Identifiable, Equatable {
    let name: String
    let type: Workout.Kind
    let target: String?
    let caloriesPerMinute: Double
    let intensity: Workout.Intensity

    var id: String { name }
}

/// Search answers: results, plus a note when the server fell back to suggestions.
struct SearchResults<Item: Decodable>: Decodable {
    let items: [Item]
    let message: String?
}

private struct FoodSearchBody: Decodable {
    let foods: [FoodResult]
    let message: String?
}

private struct ExerciseSearchBody: Decodable {
    let workouts: [ExerciseResult]
    let message: String?
}

extension APIClient {
    func searchFoods(_ query: String) async throws -> SearchResults<FoodResult> {
        let body: FoodSearchBody = try await send("GET", "api/food/search", query: [URLQueryItem(name: "query", value: query)])
        return SearchResults(items: body.foods, message: body.message)
    }

    func searchExercises(_ query: String) async throws -> SearchResults<ExerciseResult> {
        let body: ExerciseSearchBody = try await send("GET", "api/exercise/search", query: [URLQueryItem(name: "query", value: query)])
        return SearchResults(items: body.workouts, message: body.message)
    }
}
