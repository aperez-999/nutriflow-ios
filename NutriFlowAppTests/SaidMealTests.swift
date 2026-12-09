import Foundation
import Testing
@testable import NutriFlowApp

struct SaidMealTests {
    let day = DayKey(rawValue: "2026-12-09")!

    private func item(_ name: String, grams: Double, kcal: Double, protein: Double = 10) -> MealEstimate.Item {
        MealEstimate.Item(name: name, grams: grams, calories: kcal, protein: protein, carbs: 10, fats: 5)
    }

    private func mine(_ name: String, grams: Double?, kcal: Double, protein: Double) -> Meal {
        var food = meal("2026-12-08T17:00:00.000Z", calories: kcal, protein: protein)
        food.foodName = name
        food.grams = grams
        return food
    }

    @Test func yourFoodsKeepYourNumbers() throws {
        let yours = [mine("Egg", grams: 50, kcal: 72, protein: 6.3), mine("White rice", grams: 186, kcal: 242, protein: 4.4)]
        let estimate = MealEstimate(title: "Breakfast", items: [
            item("Scrambled eggs", grams: 100, kcal: 180), item("White rice", grams: 180, kcal: 230), item("Coffee", grams: 240, kcal: 5),
        ])
        let foods = SaidMeal.foods(from: estimate, yours: yours)

        #expect(foods[0].name == "Egg", "\"Eggs\" is your egg")
        #expect(foods[0].scale == 2, "Two eggs where you log one")
        #expect(foods[0].nutrition.calories == 144)
        #expect(foods[1].scale == 1, "About your usual rice: your usual amount")
        #expect(foods[1].nutrition.calories == 242)
        #expect(foods[2].yours == nil)
        #expect(foods[2].nutrition.calories == 5)

        let logged = foods[0].newMeal(as: .breakfast, on: day)
        #expect(logged.foodName == "Egg")
        #expect(logged.grams == 100)
        #expect(logged.protein == 12.6)
        #expect(foods[2].newMeal(as: .breakfast, on: day).grams == 240)

        let estimated = foods[0].switched(to: nil)
        #expect(estimated.name == "Scrambled eggs")
        #expect(estimated.nutrition.calories == 180)
    }

    @Test func theMealCanBeSaid() {
        let kinds = Meal.Kind.defaults
        #expect(SaidMeal.kind(in: "chicken and rice for lunch", kinds: kinds) == .lunch)
        #expect(SaidMeal.kind(in: "Two eggs, toast. Breakfast", kinds: kinds) == .breakfast)
        #expect(SaidMeal.kind(in: "a protein shake after the gym", kinds: kinds) == nil)
        #expect(SaidMeal.kind(in: "a couple of snacks", kinds: kinds) == .snack)
    }

    @Test func matchingNeedsEveryWord() {
        let yours = [mine("Greek yogurt", grams: 170, kcal: 100, protein: 17), mine("Blueberries", grams: 75, kcal: 43, protein: 0.5)]
        #expect(SaidMeal.match(for: "Plain greek yogurt", in: yours)?.foodName == "Greek yogurt")
        #expect(SaidMeal.match(for: "blueberry", in: yours)?.foodName == "Blueberries")
        #expect(SaidMeal.match(for: "Yogurt", in: yours)?.foodName == "Greek yogurt")
        #expect(SaidMeal.match(for: "Frozen yogurt bar", in: yours) == nil)
    }
}

struct FavoriteFoodsTests {
    @Test func starsByNameAndShowsTheLatest() {
        var stored = ""
        stored = FavoriteFoods.toggling("Greek yogurt", in: stored)
        stored = FavoriteFoods.toggling("Banana ", in: stored)
        #expect(FavoriteFoods.contains("greek yogurt", in: stored))

        var yogurt = meal("2026-12-08T17:00:00.000Z", calories: 100, protein: 17)
        yogurt.foodName = "Greek yogurt"
        var rice = meal("2026-12-08T17:00:00.000Z", calories: 240, protein: 4)
        rice.foodName = "Rice"
        #expect(FavoriteFoods.foods(in: stored, from: [rice, yogurt]).map(\.foodName) == ["Greek yogurt"])

        stored = FavoriteFoods.toggling("Greek yogurt", in: stored)
        #expect(!FavoriteFoods.contains("Greek yogurt", in: stored))
        #expect(FavoriteFoods.contains("banana", in: stored))
    }
}

struct RecentFoodsTests {
    @Test func theLastLoggedComesFirst() {
        // All of a day's foods are stored at noon: when each went in puts them in order.
        func logged(_ name: String, day: String, at time: String?) -> Meal {
            var food = meal("\(day)T17:00:00.000Z")
            food.foodName = name
            food.createdAt = time.map { date("\(day)T\($0):00.000Z") }
            return food
        }
        let meals = [
            logged("Oats", day: "2026-12-09", at: "13:00"),
            logged("Chicken", day: "2026-12-09", at: "19:00"),
            logged("Rice", day: "2026-12-08", at: "23:00"),
            logged("Banana", day: "2026-12-09", at: "15:00"),
            logged("Shake", day: "2026-12-09", at: nil),
        ]
        #expect(UsualFoods.recent(meals).map(\.foodName) == ["Shake", "Chicken", "Banana", "Oats", "Rice"])
    }
}
