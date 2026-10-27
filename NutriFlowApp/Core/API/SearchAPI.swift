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

    enum CodingKeys: String, CodingKey {
        case fdcId, description, brandOwner, dataType, nutrition, servingSize, servingSizeUnit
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
            serving = .init(label: "1 serving (\(size.fieldText) \(unit))", amount: size,
                            nutrition: nutrition.scaled(by: size / 100))
        }
        return FoodPortions(unit: unit, per100: nutrition, serving: serving)
    }
}

/// A packaged food found by its barcode.
struct BarcodeFood: Decodable, Equatable {
    let barcode: String
    let name: String
    let brand: String?
    /// "Open Food Facts" or "USDA".
    let source: String
    let unit: String
    let per100: Nutrition?
    let serving: FoodPortions.Serving?

    var displayName: String { name.titleCasedIfShouting }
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

    /// A packaged food by its barcode. Unknown barcodes are a 404 with a message to show.
    func lookUpBarcode(_ code: String) async throws -> BarcodeFood {
        let response: BarcodeResponse = try await send("GET", "api/food/barcode/\(code)")
        return response.food
    }

    func searchExercises(_ query: String) async throws -> SearchResults<ExerciseResult> {
        let body: ExerciseSearchBody = try await send("GET", "api/exercise/search", query: [URLQueryItem(name: "query", value: query)])
        return SearchResults(items: body.workouts, message: body.message)
    }
}
