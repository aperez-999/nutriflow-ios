import Foundation
import Testing
@testable import NutriFlowApp

struct NextMealTests {
    let today = DayKey(rawValue: "2026-12-09")!

    private func food(_ day: String, _ kind: Meal.Kind, _ name: String, kcal: Double, protein: Double, fats: Double = 10) -> Meal {
        var meal = meal("\(day)T17:00:00.000Z", calories: kcal, protein: protein)
        meal.foodName = name
        meal.mealType = kind
        meal.fats = fats
        return meal
    }

    /// A few weeks of real-looking lunches and dinners, and today's breakfast.
    private var history: [Meal] {
        [
            food("2026-12-01", .lunch, "Chicken rice bowl", kcal: 640, protein: 48),
            food("2026-12-03", .lunch, "Chicken rice bowl", kcal: 650, protein: 48),
            food("2026-12-05", .lunch, "Chicken rice bowl", kcal: 640, protein: 48),
            food("2026-12-04", .lunch, "Double cheeseburger", kcal: 1100, protein: 40, fats: 60),
            food("2026-12-06", .lunch, "Caesar salad", kcal: 300, protein: 10),
            food("2026-12-06", .dinner, "Salmon", kcal: 420, protein: 38, fats: 22),
            food("2026-12-06", .dinner, "Rice", kcal: 200, protein: 4, fats: 1),
            food("2026-12-09", .breakfast, "Oats", kcal: 400, protein: 20),
        ]
    }

    @Test func theNextMealIsTheFirstOneNotLoggedThatHasntPassed() {
        let kinds = Meal.Kind.defaults
        #expect(NextMeal.nextKind(loggedToday: [.breakfast], hour: 9, kinds: kinds)?.next == .lunch)
        #expect(NextMeal.nextKind(loggedToday: [.breakfast], hour: 9, kinds: kinds)?.after == [.dinner])
        #expect(NextMeal.nextKind(loggedToday: [], hour: 16, kinds: kinds)?.next == .dinner, "Lunch has passed")
        #expect(NextMeal.nextKind(loggedToday: [.dinner], hour: 21, kinds: kinds)?.next == .snack)
        #expect(NextMeal.nextKind(loggedToday: [.dinner, .snack], hour: 21, kinds: kinds) == nil)
    }

    @Test func picksTheUsualPlateThatFitsWhatsLeft() throws {
        let options = NextMeal.options(meals: history, today: today, hour: 12,
                                       left: Nutrition(calories: 1600, protein: 130, carbs: 0, fats: 0), training: .none)
        let first = try #require(options.first)
        #expect(first.kind == .lunch)
        #expect(first.plate.name == "Chicken rice bowl", "Had most, and half of what's left for lunch and dinner")
        #expect(first.reason == "Leaves about 960 kcal for dinner")
    }

    @Test func aPlateIsTheFoodsOfOneMeal() {
        let plates = NextMeal.plates(from: history, before: today)
        let dinner = plates.first { $0.foods.count == 2 }
        #expect(dinner?.name == "Salmon and Rice")
        #expect(dinner?.nutrition.calories == 620)
        #expect(plates.contains { $0.name == "Salmon" }, "Each food on its own too")
        #expect(!plates.contains { $0.name == "Oats" }, "Not today's")
        #expect(plates.first { $0.name == "Chicken rice bowl" }?.times == 3)
    }

    @Test func nothingPastTheDayOrWhenTheDayIsDone() {
        let small = NextMeal.options(meals: history, today: today, hour: 12,
                                     left: Nutrition(calories: 700, protein: 40, carbs: 0, fats: 0), training: .none)
        #expect(!small.contains { $0.plate.nutrition.calories > 750 })
        #expect(NextMeal.options(meals: history, today: today, hour: 12,
                                 left: Nutrition(calories: 100, protein: 10, carbs: 0, fats: 0), training: .none).isEmpty)
        #expect(NextMeal.options(meals: [], today: today, hour: 12,
                                 left: Nutrition(calories: 1600, protein: 130, carbs: 0, fats: 0), training: .none).isEmpty)
    }

    @Test func lightBeforeASessionAndProteinAfter() throws {
        let left = Nutrition(calories: 1600, protein: 130, carbs: 0, fats: 0)
        let before = try #require(NextMeal.options(meals: history, today: today, hour: 12, left: left, training: .before(.evening)).first)
        #expect(before.plate.nutrition.fats * 9 / before.plate.nutrition.calories <= 0.35)
        #expect(before.reason == "Light on fat before your evening session")

        let after = try #require(NextMeal.options(meals: history, today: today, hour: 12, left: left, training: .after).first)
        #expect(after.reason == "After training, 48 g of the 130 g protein left")
    }

    @Test func trainingFollowsTheLogsAndTheUsualTime() {
        #expect(NextMeal.training(workedOutToday: true, plansSession: true, time: .evening, hour: 12) == .after)
        #expect(NextMeal.training(workedOutToday: false, plansSession: true, time: .evening, hour: 12) == .before(.evening))
        #expect(NextMeal.training(workedOutToday: false, plansSession: true, time: .evening, hour: 8) == .none, "Too far ahead")
        #expect(NextMeal.training(workedOutToday: false, plansSession: true, time: .morning, hour: 12) == .none, "Already past")
        #expect(NextMeal.training(workedOutToday: false, plansSession: false, time: .evening, hour: 12) == .none, "Rest day")
        #expect(NextMeal.training(workedOutToday: false, plansSession: true, time: .varies, hour: 12) == .none)
    }
}
