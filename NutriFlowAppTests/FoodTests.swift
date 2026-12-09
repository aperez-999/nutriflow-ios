import Foundation
import Testing
@testable import NutriFlowApp

struct PortionTests {
    let yogurt = Nutrition(calories: 59, protein: 10, carbs: 3.6, fats: 0.4)
    let rice = Nutrition(calories: 130, protein: 2.7, carbs: 28, fats: 0.3)

    @Test func brandedFoodsStartAtOneServing() throws {
        let portions = FoodPortions(unit: "g", per100: yogurt,
                                    serving: .init(label: "1 container (150 g)", amount: 150, nutrition: yogurt.scaled(by: 1.5)))
        var portion = portions.defaultPortion(for: .metric)

        #expect(portion.unit.kind == .serving)
        #expect(portions.nutrition(for: portion).protein == 15)
        portion.quantity = 2
        #expect(portions.nutrition(for: portion).calories == 177)
        #expect(portion.description == "2 servings")

        // The same yogurt in grams: 1 serving is 150 g.
        let grams = Portion(unit: portions.units(for: .metric)[0], quantity: 1).converted(to: .gram)
        #expect(grams.quantity == 150)
        #expect(portions.nutrition(for: Portion(unit: .gram, quantity: 50)).protein == 5)
    }

    @Test func aServingReadsAsThePackagePrintsIt() {
        // 346.7 kcal per 100 g works out to 208 for 60 g; the label prints 210.
        let portions = FoodPortions(unit: "g", per100: Nutrition(calories: 346.7, protein: 33.3, carbs: 36.7, fats: 11.7),
                                    serving: .init(label: "1 bar (60 g)", amount: 60,
                                                   nutrition: Nutrition(calories: 210, protein: 20, carbs: 22, fats: 7)))
        #expect(portions.nutrition(for: portions.defaultPortion(for: .metric)).calories == 210)
        #expect(portions.nutrition(for: Portion(unit: portions.units(for: .metric)[0], quantity: 2)).protein == 40)
        #expect(portions.nutrition(for: Portion(unit: .gram, quantity: 30)).calories.rounded() == 104, "Grams scale per 100 g")
    }

    @Test func plainFoodsStartAtTheirFirstHouseholdMeasure() {
        let portions = FoodPortions(unit: "g", per100: rice, serving: nil,
                                    measures: [.init(label: "cup, cooked", grams: 158)])
        let portion = portions.defaultPortion(for: .metric)

        #expect(portion.description == "1 cup, cooked")
        #expect(portions.nutrition(for: portion).calories.fieldText == "205.4")
        #expect(portions.equivalent(of: portion) == "= 158 g")
        #expect(Portion(unit: portion.unit, quantity: 1.5).description == "1.5 cups, cooked")
        #expect(portions.units(for: .metric).map(\.name) == ["cup, cooked", "g", "oz", "ml", "fl oz"])
        #expect(portions.units(for: .us).map(\.name) == ["cup, cooked", "oz", "g", "fl oz", "ml"])
    }

    @Test func withoutAServingOrMeasureItIsAWeightInTheirUnits() {
        let portions = FoodPortions(unit: "g", per100: yogurt, serving: nil)
        #expect(portions.defaultPortion(for: .metric) == Portion(unit: .gram, quantity: 100))
        #expect(portions.defaultPortion(for: .us) == Portion(unit: .ounce, quantity: 4))
        #expect(portions.equivalent(of: Portion(unit: .ounce, quantity: 4)) == "= 113 g")

        let milk = FoodPortions(unit: "ml", per100: Nutrition(calories: 61, protein: 3.2, carbs: 4.8, fats: 3.3), serving: nil)
        #expect(milk.defaultPortion(for: .us) == Portion(unit: .fluidOunce, quantity: 8))
        #expect(milk.units(for: .metric).map(\.name) == ["ml", "fl oz", "cup", "g", "oz"])
    }

    @Test func switchingUnitsKeepsTheAmountOfFood() {
        #expect(Portion(unit: .ounce, quantity: 4).converted(to: .gram).quantity == 110, "113 g, to the nearest 10")
        #expect(Portion(unit: .gram, quantity: 150).converted(to: .ounce).quantity == 5.5)
        let cup = PortionUnit(kind: .measure, name: "cup, cooked", size: 158)
        #expect(Portion(unit: .gram, quantity: 240).converted(to: cup).quantity == 1.5)
    }

    @Test func aServingWithoutAWeightScalesByItself() {
        let bar = Nutrition(calories: 210, protein: 20, carbs: 22, fats: 7)
        let portions = FoodPortions(unit: "g", per100: nil, serving: .init(label: "1 bar", amount: nil, nutrition: bar))
        #expect(portions.units(for: .metric).map(\.kind) == [.serving], "Nothing to weigh it by")
        #expect(portions.nutrition(for: Portion(unit: portions.units(for: .metric)[0], quantity: 2)).calories == 420)
    }

    @Test func pluralsReadNaturally() {
        #expect(PortionUnit.plural("banana") == "bananas")
        #expect(PortionUnit.plural("medium slice") == "medium slices")
        #expect(PortionUnit.plural("linear inch") == "linear inches")
        #expect(PortionUnit.plural("5.3 oz container") == "5.3 oz containers")
        #expect(PortionUnit.plural("whole") == "whole")
    }

    @Test func readsUnitsTheWayDatabasesWriteThem() {
        #expect(FoodPortions.unit(from: "MLT") == "ml")
        #expect(FoodPortions.unit(from: "GRM") == "g")
        #expect(FoodPortions.unit(from: nil) == "g")
    }
}

struct PortionSuggestionTests {
    let chicken = FoodPortions(unit: "g", per100: Nutrition(calories: 165, protein: 31, carbs: 0, fats: 3.6), serving: nil)
    let rice = FoodPortions(unit: "g", per100: Nutrition(calories: 130, protein: 2.7, carbs: 28, fats: 0.3), serving: nil,
                            measures: [.init(label: "cup, cooked", grams: 158)])

    @Test func proteinFoodsCoverThisMealsShareOfTheProteinLeft() throws {
        // Dinner time, 60 g of protein and 900 kcal left: all of it is this meal's.
        let left = Nutrition(calories: 900, protein: 60, carbs: 0, fats: 0)
        let portion = try #require(PortionSuggestion.suggest(chicken, in: .gram, left: left, hour: 19))
        #expect(portion.quantity == 190, "60 g of protein is 194 g of chicken, to the nearest 10")
        // At breakfast the same day is shared over three meals.
        #expect(PortionSuggestion.suggest(chicken, in: .gram, left: left, hour: 8)?.quantity == 60)
    }

    @Test func otherFoodsAreSizedAsASide() throws {
        let left = Nutrition(calories: 900, protein: 60, carbs: 0, fats: 0)
        let cup = try #require(rice.units(for: .metric).first)
        // A third of this meal's 900 kcal: 300 kcal is 1.46 cups, to the nearest half.
        #expect(PortionSuggestion.suggest(rice, in: cup, left: left, hour: 19)?.quantity == 1.5)
    }

    @Test func nothingWhenTheDayIsDone() {
        let left = Nutrition(calories: 40, protein: 0, carbs: 0, fats: 0)
        #expect(PortionSuggestion.suggest(chicken, in: .gram, left: left, hour: 19) == nil)
    }
}

struct FoodResultTests {
    @Test func usdaBrandedFoodsHaveARealServing() async throws {
        let json = #"{"foods":[{"fdcId":2,"description":"GREEK YOGURT","brandOwner":"CHOBANI","dataType":"Branded","nutrition":{"calories":59,"protein":10,"carbs":3.6,"fats":0.4},"servingSize":150,"servingSizeUnit":"GRM","householdServing":"1 Container"}]}"#
        let food = try #require(try await StubServer(status: 200, json: json).client.searchFoods("yogurt").items.first)

        #expect(food.id == "2")
        #expect(food.portions.serving?.label == "1 container (150 g)")
        #expect(food.portions.nutrition(for: food.portions.defaultPortion()).protein == 15)
    }

    @Test func plainUsdaFoodsComeWithHouseholdMeasures() async throws {
        let json = #"{"foods":[{"fdcId":3,"description":"Banana, raw","dataType":"Survey (FNDDS)","nutrition":{"calories":97,"protein":1.1,"carbs":23,"fats":0.3},"servingSize":100,"servingSizeUnit":"g","measures":[{"label":"banana","grams":126},{"label":"cup","grams":150}]}]}"#
        let food = try #require(try await StubServer(status: 200, json: json).client.searchFoods("banana").items.first)

        #expect(food.portions.serving == nil)
        #expect(food.portions.defaultPortion().description == "1 banana")
        #expect(food.portions.nutrition(for: food.portions.defaultPortion()).calories.rounded() == 122)
    }

    /// When USDA is down the server suggests foods whose ids are text; they used to fail to load.
    @Test func fallbackSuggestionsLoadAndArePerServing() async throws {
        let json = #"{"foods":[{"fdcId":"fallback-food-1","description":"Greek yogurt bowl","brandOwner":null,"dataType":"Fallback","nutrition":{"calories":190,"protein":17,"carbs":16,"fats":4,"fiber":0,"sugar":0,"sodium":0},"servingSize":1,"servingSizeUnit":"serving"}],"totalResults":0,"message":"USDA search is unavailable right now. Showing fallback suggestions."}"#
        let results = try await StubServer(status: 200, json: json).client.searchFoods("yogurt")
        let food = try #require(results.items.first)

        #expect(food.id == "fallback-food-1")
        #expect(food.portions.per100 == nil)
        #expect(food.portions.nutrition(for: food.portions.defaultPortion()).calories == 190)
        #expect(results.message != nil)
    }

    @Test func aDescribedMealComesBackAsItems() async throws {
        let json = #"{"title":"Chicken burrito bowl","items":[{"name":"Grilled chicken","grams":113,"calories":180,"protein":32,"carbs":0,"fats":7},{"name":"White rice","grams":150,"calories":195,"protein":4,"carbs":43,"fats":0.4}]}"#
        let server = StubServer(status: 200, json: json)
        let estimate = try await server.client.estimateMeal("chicken bowl", token: "t")

        #expect(server.lastRequest?.httpMethod == "POST")
        #expect(server.lastRequest?.url?.path() == "/api/food/estimate")
        #expect(try server.lastBody() == ["description": "chicken bowl"])
        #expect(estimate.title == "Chicken burrito bowl")
        #expect(estimate.items.map(\.grams) == [113, 150])
        #expect(estimate.items[0].nutrition.protein == 32)
    }
}

struct BarcodeTests {
    @Test func readsAFoodAndNamesItWithItsBrand() async throws {
        let json = #"{"food":{"barcode":"038000138416","name":"Original Potato Crisps","brand":"Pringles","source":"Open Food Facts","unit":"g","per100":{"calories":536,"protein":3.5,"carbs":57,"fats":32},"serving":{"label":"1 portion (28.349 g)","amount":28.3,"nutrition":{"calories":151.7,"protein":1,"carbs":16.1,"fats":9.1}}}}"#
        let server = StubServer(status: 200, json: json)
        let food = try await server.client.lookUpBarcode("038000138416")

        #expect(server.lastRequest?.url?.path() == "/api/food/barcode/038000138416")
        #expect(food.logName == "Pringles Original Potato Crisps")
        #expect(food.portions.defaultPortion().unit.kind == .serving)
        #expect(food.portions.unit == "g")
    }

    @Test func doesNotRepeatABrandTheNameAlreadyHas() async throws {
        let json = #"{"food":{"barcode":"3017620422003","name":"Nutella","brand":"NUTELLA","source":"Open Food Facts","unit":"g","per100":{"calories":539,"protein":6.3,"carbs":57.5,"fats":30.9},"serving":null}}"#
        let food = try await StubServer(status: 200, json: json).client.lookUpBarcode("3017620422003")

        #expect(food.logName == "Nutella")
        #expect(food.displayBrand == "Nutella")
        #expect(food.portions.defaultPortion(for: .metric) == Portion(unit: .gram, quantity: 100))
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

    @Test func searchFindsYourOwnFoodsByTheStartOfTheirWords() {
        let foods = [
            meal("2026-10-26T16:00:00.000Z", id: "a").named("Chicken breast, grilled"),
            meal("2026-10-25T16:00:00.000Z", id: "b").named("Chickpea salad"),
            meal("2026-10-24T16:00:00.000Z", id: "c").named("Crème brûlée"),
            meal("2026-10-23T16:00:00.000Z", id: "d").named("Breaded chicken"),
        ]
        #expect(UsualFoods.matching("chick br", in: foods).map(\.id) == ["a", "d"], "Every word, in any order")
        #expect(UsualFoods.matching("chick", in: foods, limit: 2).map(\.id) == ["a", "b"], "In the order given, up to the limit")
        #expect(UsualFoods.matching("creme", in: foods).map(\.id) == ["c"], "Accents don't matter")
        #expect(UsualFoods.matching("icken", in: foods).isEmpty, "Only the start of a word")
        #expect(UsualFoods.matching("  ", in: foods).isEmpty)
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

        #expect(fit.headline == "Fits today")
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

        #expect(fit.headline == "Goes past today’s calories")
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
