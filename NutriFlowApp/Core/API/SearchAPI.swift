import Foundation

/// A food from the USDA search. USDA's numbers are per 100 g (or ml); the server's fallback
/// suggestions, used when USDA is down, are per serving.
struct FoodResult: Decodable, Identifiable, Equatable {
    let id: String
    let description: String
    let brandOwner: String?
    let dataType: String?
    let nutrition: Nutrition
    let servingSize: Double?
    let servingSizeUnit: String?
    /// A packaged food's serving as its label words it ("2 Tbsp").
    let householdServing: String?
    /// Plain foods' household measures ("cup, cooked" = 158 g).
    let measures: [FoodPortions.Measure]

    enum CodingKeys: String, CodingKey {
        case fdcId, description, brandOwner, dataType, nutrition, servingSize, servingSizeUnit, householdServing, measures
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        description = try container.decode(String.self, forKey: .description)
        // USDA ids are numbers; the fallback suggestions' ids are text.
        id = (try? container.decode(Int.self, forKey: .fdcId)).map(String.init)
            ?? (try? container.decode(String.self, forKey: .fdcId))
            ?? description
        brandOwner = try container.decodeIfPresent(String.self, forKey: .brandOwner)
        dataType = try container.decodeIfPresent(String.self, forKey: .dataType)
        nutrition = try container.decode(Nutrition.self, forKey: .nutrition)
        servingSize = try container.decodeIfPresent(Double.self, forKey: .servingSize)
        servingSizeUnit = try container.decodeIfPresent(String.self, forKey: .servingSizeUnit)
        householdServing = try container.decodeIfPresent(String.self, forKey: .householdServing)
        measures = try container.decodeIfPresent([FoodPortions.Measure].self, forKey: .measures) ?? []
    }

    /// USDA writes branded foods in capitals; show them in title case.
    var displayName: String { description.titleCasedIfShouting }

    var portions: FoodPortions {
        if servingSizeUnit == "serving" {
            return FoodPortions(unit: "g", per100: nil,
                                serving: .init(label: "1 serving", amount: nil, nutrition: nutrition))
        }
        let unit = FoodPortions.unit(from: servingSizeUnit)
        // Only branded foods have a real serving; the others come back with a placeholder 100 g.
        var serving: FoodPortions.Serving?
        if dataType == "Branded", let size = servingSize, size > 0 {
            let words = householdServing.map { $0.lowercased() } ?? "1 serving"
            serving = .init(label: "\(words) (\(size.fieldText) \(unit))", amount: size,
                            nutrition: nutrition.scaled(by: size / 100))
        }
        return FoodPortions(unit: unit, per100: nutrition, serving: serving, measures: measures)
    }
}

/// A packaged food found by its barcode.
struct BarcodeFood: Codable, Equatable {
    let barcode: String
    /// From a label photo it may be empty until the user names it.
    var name: String
    let brand: String?
    /// "Open Food Facts" or "USDA".
    let source: String
    let unit: String
    let per100: Nutrition?
    let serving: FoodPortions.Serving?
    /// How sure the lookup is, from checking both databases (see `Check`). Nil from a label
    /// photo, or from a server that doesn't check.
    var check: Check?

    /// "agree": both databases have it with the same numbers. "single": one has it and its
    /// numbers add up. "differ": they disagree, and these are the numbers that add up.
    /// "macros": the listed calories didn't fit the macros, so they were worked out from them.
    enum Check: String, Codable {
        case agree, single, differ, macros
        /// Worth checking against the package before trusting it.
        var isUnsure: Bool { self == .differ || self == .macros }
    }

    var displayName: String { name.titleCasedIfShouting }
    /// Added by the user from a photo of its label.
    var isFromLabel: Bool { source == "Nutrition label" }
    var displayBrand: String? { brand?.titleCasedIfShouting }

    /// What to call it in the log: the brand, unless the name already says it.
    var logName: String {
        guard let brand = displayBrand, !displayName.localizedCaseInsensitiveContains(brand) else { return displayName }
        return "\(brand) \(displayName)"
    }

    var portions: FoodPortions {
        FoodPortions(unit: FoodPortions.unit(from: unit), per100: per100, serving: serving)
    }
}

private struct BarcodeResponse: Decodable {
    let food: BarcodeFood
}

extension String {
    /// Databases write some products in capitals; show those in title case.
    var titleCasedIfShouting: String {
        self == uppercased() && self != lowercased() ? capitalized : self
    }
}

/// A described workout ("45 min push day"), read for the user to check before logging. The
/// calories are MET × weight × hours, so changing the minutes can work them out again.
struct WorkoutEstimate: Decodable, Equatable {
    struct Read: Decodable, Equatable {
        /// Each exercise and set named, weights in kilograms; empty when none were.
        var exercises: [Workout.Exercise]? = nil
        let workoutName: String
        let type: Workout.Kind
        let duration: Double
        let intensity: Workout.Intensity
        let met: Double
        let caloriesBurned: Double
    }
    let workout: Read
    let kg: Double

    var caloriesPerMinute: Double { workout.met * kg / 60 }
}

/// An AI estimate of a described meal, item by item, for the user to check before logging.
struct MealEstimate: Decodable, Equatable {
    struct Item: Decodable, Equatable {
        let name: String
        /// The amount the numbers are for.
        let grams: Double
        let calories: Double
        let protein: Double
        let carbs: Double
        let fats: Double
        var fiber: Double?
        var sugar: Double?
        var sodium: Double?

        var nutrition: Nutrition {
            Nutrition(calories: calories, protein: protein, carbs: carbs, fats: fats, fiber: fiber ?? 0, sugar: sugar ?? 0, sodium: sodium ?? 0)
        }
    }

    let title: String
    let items: [Item]
    var allowance: Allowance?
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

    /// Counts a search result as logged, so the foods people pick come first in the search.
    /// No account is attached to the count.
    func foodPicked(_ fdcId: String, token: String) async throws {
        let _: EmptyResponse = try await send("POST", "api/food/picked", body: ["fdcId": fdcId], token: token)
    }

    /// A packaged food by its barcode. Unknown barcodes are a 404 with a message to show.
    func lookUpBarcode(_ code: String) async throws -> BarcodeFood {
        let response: BarcodeResponse = try await send("GET", "api/food/barcode/\(code)")
        return response.food
    }

    /// "Chicken, rice and beans" as items with numbers. Needs an account (it costs a model call).
    func estimateMeal(_ description: String, token: String) async throws -> MealEstimate {
        try await send("POST", "api/food/estimate", body: ["description": description], token: token)
    }

    /// A photo of a meal (a shrunk JPEG, see `MealPhoto`) as items with numbers, with an optional
    /// note for what the photo can't show. The photo goes to the estimate and isn't kept.
    func estimateMealPhoto(_ jpeg: Data, note: String, token: String) async throws -> MealEstimate {
        do {
            return try await send("POST", "api/food/estimate-photo",
                                  body: ["photo": jpeg.base64EncodedString(), "note": note], token: token)
        } catch APIError.server(status: 404, _) {
            // A server from before photo estimates.
            throw APIError.server(status: 404, message: "Photo estimates aren’t available yet. Describe it works in the meantime.")
        }
    }

    /// A photo of a Nutrition Facts label (a shrunk JPEG) read as a product, for a barcode the
    /// databases don't know. The photo goes to the reading and isn't kept.
    func readLabel(_ jpeg: Data, barcode: String, token: String) async throws -> BarcodeFood {
        do {
            return try await send("POST", "api/food/read-label",
                                  body: ["photo": jpeg.base64EncodedString(), "barcode": barcode], token: token)
        } catch APIError.server(status: 404, _) {
            throw APIError.server(status: 404, message: "Reading labels isn’t available yet. Type the numbers instead.")
        }
    }

    /// A described workout read by the AI; its calories are worked out from your weight.
    func estimateWorkout(_ description: String, token: String) async throws -> WorkoutEstimate {
        try await send("POST", "api/workouts/estimate", body: ["description": description], token: token)
    }

    func searchExercises(_ query: String) async throws -> SearchResults<ExerciseResult> {
        let body: ExerciseSearchBody = try await send("GET", "api/exercise/search", query: [URLQueryItem(name: "query", value: query)])
        return SearchResults(items: body.workouts, message: body.message)
    }
}
