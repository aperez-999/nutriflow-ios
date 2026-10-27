import Foundation
import Testing
@testable import NutriFlowApp

struct PortionTests {
    let yogurt = Nutrition(calories: 59, protein: 10, carbs: 3.6, fats: 0.4)

    @Test func brandedFoodsStartAtOneServing() throws {
        let portions = FoodPortions(unit: "g", per100: yogurt,
                                    serving: .init(label: "1 container (150 g)", amount: 150, nutrition: yogurt.scaled(by: 1.5)))
        var portion = portions.defaultPortion

        #expect(portion.mode == .servings)
        #expect(portions.nutrition(for: portion).protein == 15)
        portion.servings = 2
        #expect(portions.nutrition(for: portion).calories == 177)
        #expect(portions.describe(portion) == "2 servings")

        portion.mode = .amount
        portion.amount = 50
        #expect(portions.nutrition(for: portion).protein == 5)
        #expect(portions.describe(portion) == "50 g")
    }

    @Test func foodsWithoutAServingStartAt100Grams() {
        let portions = FoodPortions(unit: "g", per100: yogurt, serving: nil)
        #expect(portions.defaultPortion.mode == .amount)
        #expect(portions.nutrition(for: portions.defaultPortion) == yogurt)
    }

    @Test func aServingWithAKnownSizeScalesByGramsToo() {
        let bar = Nutrition(calories: 210, protein: 20, carbs: 22, fats: 7)
        let portions = FoodPortions(unit: "g", per100: nil, serving: .init(label: "1 bar (60 g)", amount: 60, nutrition: bar))
        #expect(portions.nutrition(for: Portion(mode: .amount, amount: 30)).calories == 105)
        #expect(!portions.allowsAmount)
    }

    @Test func readsUnitsTheWayDatabasesWriteThem() {
        #expect(FoodPortions.unit(from: "MLT") == "ml")
        #expect(FoodPortions.unit(from: "GRM") == "g")
        #expect(FoodPortions.unit(from: nil) == "g")
    }
}

struct FoodResultTests {
    @Test func usdaBrandedFoodsHaveARealServing() async throws {
        let json = #"{"foods":[{"fdcId":2,"description":"GREEK YOGURT","brandOwner":"CHOBANI","dataType":"Branded","nutrition":{"calories":59,"protein":10,"carbs":3.6,"fats":0.4},"servingSize":150,"servingSizeUnit":"GRM"}]}"#
        let food = try #require(try await StubServer(status: 200, json: json).client.searchFoods("yogurt").items.first)

        #expect(food.id == "2")
        #expect(food.portions.serving?.label == "1 serving (150 g)")
        #expect(food.portions.nutrition(for: food.portions.defaultPortion).protein == 15)
    }

    @Test func otherUsdaFoodsArePer100Grams() async throws {
        let json = #"{"foods":[{"fdcId":3,"description":"Banana, raw","dataType":"Foundation","nutrition":{"calories":89,"protein":1.1,"carbs":23,"fats":0.3},"servingSize":100,"servingSizeUnit":"g"}]}"#
        let food = try #require(try await StubServer(status: 200, json: json).client.searchFoods("banana").items.first)

        #expect(food.portions.serving == nil)
        #expect(food.portions.describe(food.portions.defaultPortion) == "100 g")
    }

    /// When USDA is down the server suggests foods whose ids are text; they used to fail to load.
    @Test func fallbackSuggestionsLoadAndArePerServing() async throws {
        let json = #"{"foods":[{"fdcId":"fallback-food-1","description":"Greek yogurt bowl","brandOwner":null,"dataType":"Fallback","nutrition":{"calories":190,"protein":17,"carbs":16,"fats":4,"fiber":0,"sugar":0,"sodium":0},"servingSize":1,"servingSizeUnit":"serving"}],"totalResults":0,"message":"USDA search is unavailable right now. Showing fallback suggestions."}"#
        let results = try await StubServer(status: 200, json: json).client.searchFoods("yogurt")
        let food = try #require(results.items.first)

        #expect(food.id == "fallback-food-1")
        #expect(food.portions.per100 == nil)
        #expect(food.portions.nutrition(for: food.portions.defaultPortion).calories == 190)
        #expect(results.message != nil)
    }
}

struct BarcodeTests {
    @Test func readsAFoodAndNamesItWithItsBrand() async throws {
        let json = #"{"food":{"barcode":"038000138416","name":"Original Potato Crisps","brand":"Pringles","source":"Open Food Facts","unit":"g","per100":{"calories":536,"protein":3.5,"carbs":57,"fats":32},"serving":{"label":"1 portion (28.349 g)","amount":28.3,"nutrition":{"calories":151.7,"protein":1,"carbs":16.1,"fats":9.1}}}}"#
        let server = StubServer(status: 200, json: json)
        let food = try await server.client.lookUpBarcode("038000138416")

        #expect(server.lastRequest?.url?.path() == "/api/food/barcode/038000138416")
        #expect(food.logName == "Pringles Original Potato Crisps")
        #expect(food.portions.defaultPortion.mode == .servings)
        #expect(food.portions.unit == "g")
    }

    @Test func doesNotRepeatABrandTheNameAlreadyHas() async throws {
        let json = #"{"food":{"barcode":"3017620422003","name":"Nutella","brand":"NUTELLA","source":"Open Food Facts","unit":"g","per100":{"calories":539,"protein":6.3,"carbs":57.5,"fats":30.9},"serving":null}}"#
        let food = try await StubServer(status: 200, json: json).client.lookUpBarcode("3017620422003")

        #expect(food.logName == "Nutella")
        #expect(food.displayBrand == "Nutella")
        #expect(food.portions.defaultPortion.mode == .amount)
    }

    @Test func anUnknownBarcodeCarriesTheServersMessage() async {
        let message = "We couldn't find that barcode. You can still log it by typing the numbers."
        let api = StubServer(status: 404, json: #"{"message":"\#(message)"}"#).client

        await #expect(throws: APIError.server(status: 404, message: message)) {
            try await api.lookUpBarcode("00000000")
        }
    }
}

struct UsualFoodsTests {
    @Test func ranksByHowOftenThenHowRecently() {
        let meals = [
            meal("2026-10-20T16:00:00.000Z", calories: 300, id: "a1").named("Oats"),
            meal("2026-10-22T16:00:00.000Z", calories: 320, id: "a2").named("oats "),
            meal("2026-10-26T16:00:00.000Z", calories: 500, id: "b1").named("Rice bowl"),
            meal("2026-10-27T16:00:00.000Z", calories: 200, id: "c1").named("Apple"),
            meal("2026-10-21T16:00:00.000Z", calories: 210, id: "c2").named("Apple"),
            meal("2026-10-25T16:00:00.000Z", calories: 90, id: "d1").named("   "),
        ]
        let usual = UsualFoods.from(meals, limit: 3)

        #expect(usual.map(\.id) == ["c1", "a2", "b1"], "Apple and oats twice each (apple more recent), then the rice bowl")
        #expect(usual[1].calories == 320, "The latest version of a food")
    }

    @Test func loggingAgainKeepsTheNumbers() {
        let rice = meal("2026-10-26T16:00:00.000Z", calories: 500, protein: 30).named("Rice bowl")
        let again = NewMeal(again: rice, as: .dinner, on: DayKey(rawValue: "2026-10-27")!)
        #expect(again.foodName == "Rice bowl")
        #expect(again.calories == 500)
        #expect(again.mealType == .dinner)
    }
}

struct FoodFitTests {
    let now = date("2026-10-27T18:00:00.000Z")

    func summary(eaten calories: Double, protein: Double, trained: Bool = false) -> DaySummary {
        DaySummary(
            meals: calories > 0 ? [meal("2026-10-27T16:00:00.000Z", calories: calories, protein: protein)] : [],
            workouts: trained ? [workout("2026-10-27T16:00:00.000Z")] : [],
            checkIns: [], goals: goals, now: now, calendar: newYork
        )
    }

    @Test func aFoodThatFits() {
        let fit = FoodFit(adding: Nutrition(calories: 400, protein: 30, carbs: 40, fats: 10),
                          to: summary(eaten: 1000, protein: 60), targets: FuelTargets(goals: goals))

        #expect(fit.headline == "Fits today.")
        #expect(fit.notes == [
            "A strong protein hit: 30 g, taking you to 60% of today’s protein.",
            "Leaves 600 kcal for the rest of today.",
        ])
        #expect(fit.calorieFractions.before == 0.5)
        #expect(fit.calorieFractions.after == 0.7)
    }

    @Test func aFoodThatGoesPastTheGoal() {
        let fit = FoodFit(adding: Nutrition(calories: 600, protein: 5, carbs: 60, fats: 35),
                          to: summary(eaten: 1800, protein: 100), targets: FuelTargets(goals: goals))

        #expect(fit.headline == "Goes past today’s calories.")
        #expect(fit.notes[0] == "Takes you to 70% of today’s protein.")
        #expect(fit.notes[1] == "400 kcal past your 2,000 kcal goal.")
        #expect(fit.calorieFractions.after == 1, "The bar stops at the goal")
    }

    @Test func proteinAfterASessionIsWellTimed() {
        let fit = FoodFit(adding: Nutrition(calories: 200, protein: 25, carbs: 10, fats: 3),
                          to: summary(eaten: 0, protein: 0, trained: true), targets: FuelTargets(goals: goals))
        #expect(fit.notes.last == "Well timed after today’s session.")
    }
}

private extension Meal {
    func named(_ name: String) -> Meal {
        var meal = self
        meal.foodName = name
        return meal
    }
}
