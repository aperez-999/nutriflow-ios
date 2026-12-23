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
        #expect(NextMeal.nextKind(loggedToday: [], hour: 16, kinds: kinds)?.next == .lunch, "Breakfast is over, lunch is still missing")
        #expect(NextMeal.nextKind(loggedToday: [.lunch], hour: 16, kinds: kinds)?.next == .dinner)
        #expect(NextMeal.nextKind(loggedToday: [.lunch, .dinner], hour: 21, kinds: kinds)?.next == .snack)
        #expect(NextMeal.nextKind(loggedToday: [.lunch, .dinner, .snack], hour: 21, kinds: kinds) == nil)
        #expect(NextMeal.nextKind(loggedToday: [], hour: 22, kinds: kinds) == nil, "The day is over")
    }

    @Test func picksTheUsualPlateThatFitsWhatsLeft() throws {
        let options = NextMeal.options(meals: history, today: today, hour: 12,
                                       left: Nutrition(calories: 1600, protein: 130, carbs: 0, fats: 0), training: .none)
        let first = try #require(options.first)
        #expect(first.kind == .lunch)
        #expect(first.plate.name == "Chicken rice bowl", "Had most, and half of what's left for lunch and dinner")
        #expect(first.note == "Your usual")
    }

    @Test func theUsualPlateFollowsWhatYouEatAndTakesTurns() throws {
        // Rice and beans every lunch, with chicken or ground beef; a salad once.
        var meals: [Meal] = []
        let days = ["2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05", "2026-12-07", "2026-12-08"]
        for (index, day) in days.enumerated() {
            meals.append(food(day, .lunch, "White rice", kcal: 260, protein: 5, fats: 1))
            meals.append(food(day, .lunch, "Black beans", kcal: 130, protein: 8, fats: 1))
            meals.append(index.isMultiple(of: 2) ? food(day, .lunch, "Chicken breast", kcal: 250, protein: 46, fats: 5)
                                                 : food(day, .lunch, "Ground beef", kcal: 330, protein: 30, fats: 20))
        }
        meals.append(food("2026-12-06", .lunch, "Side salad", kcal: 80, protein: 2))

        let plate = try #require(NextMeal.usualPlate(for: .lunch, meals: meals, before: today))
        // Ground beef was last on the 8th, chicken on the 7th: chicken's turn.
        #expect(plate.name == "White rice, Chicken breast and Black beans")
        #expect(plate.nutrition.calories == 640)

        let options = NextMeal.options(meals: meals, today: today, hour: 12,
                                       left: Nutrition(calories: 1600, protein: 130, carbs: 0, fats: 0), training: .none)
        #expect(options.first?.plate == plate)
        #expect(options.first?.note == "Your usual")
        #expect(plate.shorterNames == ["White rice, Chicken breast and 1 more", "White rice and 2 more", "3 foods"])
        #expect(NextMeal.usualPlate(for: .dinner, meals: meals, before: today) == nil, "No dinners logged")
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
        #expect(before.note == "Light before training")

        let after = try #require(NextMeal.options(meals: history, today: today, hour: 12, left: left, training: .after).first)
        #expect(after.note == "After training")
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

struct PlateAmountTests {
    @Test func quartersReadAsFractions() {
        #expect(PlateSheet.quarters(1.25) == "1¼")
        #expect(PlateSheet.quarters(0.75) == "¾")
        #expect(PlateSheet.quarters(2) == "2")
        #expect(PlateSheet.quarters(0.5) == "½")
    }
}
