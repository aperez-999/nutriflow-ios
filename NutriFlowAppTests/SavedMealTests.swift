import Foundation
import Testing
@testable import NutriFlowApp

struct SavedMealTests {
    let breakfast = SavedMeal(id: "65a1b2c3d4e5f60718293a4b", name: "Usual breakfast", items: [
        .init(name: "Overnight oats", calories: 420, protein: 24, carbs: 55, fats: 11, fiber: 8),
        .init(name: "Banana", calories: 105, protein: 1.3, carbs: 27, fats: 0.4),
    ])

    @Test func loggingASavedMealIsOneEntryWithItsTotalsAndFoods() {
        let meal = NewMeal(saved: breakfast, as: .breakfast, on: DayKey(rawValue: "2026-12-06")!)
        #expect(meal.foodName == "Usual breakfast")
        #expect(meal.calories == 525)
        #expect(meal.protein == 25.3)
        #expect(meal.fats == 11.4)
        #expect(meal.fiber == 8)
        #expect(meal.sugar == nil, "Unknown stays unknown")
        #expect(meal.notes == "Overnight oats, Banana")
        #expect(breakfast.summary == "2 foods · 525 kcal")
    }

    @Test func theAccountCarriesItsSavedMealsAndOlderOnesHaveNone() throws {
        let json = """
        {"_id":"u1","username":"Rae","email":"r@example.com",
         "goals":{"dailyCalories":2000,"dailyProtein":150,"weeklyWorkouts":4},
         "savedMeals":[{"id":"65a1b2c3d4e5f60718293a4b","name":"Usual breakfast",
           "items":[{"name":"Banana","calories":105,"protein":1.3,"carbs":27,"fats":0.4}]}]}
        """
        let user = try JSONDecoder().decode(User.self, from: Data(json.utf8))
        #expect(user.savedMeals.first?.name == "Usual breakfast")
        #expect(user.savedMeals.first?.items.first?.calories == 105)

        let older = try JSONDecoder().decode(User.self, from: Data("""
        {"_id":"u1","username":"Rae","email":"r@example.com","goals":{"dailyCalories":2000,"dailyProtein":150,"weeklyWorkouts":4}}
        """.utf8))
        #expect(older.savedMeals.isEmpty)
    }

    @Test func aSavedMealIsSentWithoutTheAppsOwnFoodIds() throws {
        let data = try JSONEncoder().encode(breakfast)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let item = try #require((object["items"] as? [[String: Any]])?.first)
        #expect(object["name"] as? String == "Usual breakfast")
        #expect(item["id"] == nil)
        #expect(item["name"] as? String == "Overnight oats")
    }
}
