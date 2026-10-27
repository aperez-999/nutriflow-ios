import Foundation
import Testing
@testable import NutriFlowApp

struct FuelTargetsTests {
    @Test func withoutMacroTargetsFatIs30PercentAndCarbsTheRest() {
        let targets = FuelTargets(goals: .init(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 4))
        #expect(targets.fats == 67)
        #expect(targets.carbs == 199)
        #expect(targets.protein == 150)
    }

    @Test func savedMacroTargetsWin() {
        let targets = FuelTargets(goals: .init(dailyCalories: 2200, dailyProtein: 160, weeklyWorkouts: 4, dailyCarbs: 250, dailyFats: 70))
        #expect(targets == FuelTargets(calories: 2200, protein: 160, carbs: 250, fats: 70))
    }

    @Test func pushDaysAddCarbsAndRecoveryDaysTakeSomeAway() {
        let base = FuelTargets(calories: 2200, protein: 160, carbs: 250, fats: 70)

        let push = base.adjusted(for: .high)
        #expect(push.carbs == 300)
        #expect(push.calories == 2400)
        #expect(push.protein == 160 && push.fats == 70)

        let recovery = base.adjusted(for: .low)
        #expect(recovery.carbs == 213)
        #expect(recovery.calories == 2052)

        #expect(base.adjusted(for: .moderate) == base)
    }

    @Test func turningOffFollowKeepsTargetsFixed() {
        var goals = User.Goals(dailyCalories: 2200, dailyProtein: 160, weeklyWorkouts: 4, dailyCarbs: 250, dailyFats: 70)
        goals.fuelFollowsVerdict = false
        #expect(FuelTargets.today(goals: goals, level: .high).carbs == 250)
        #expect(FuelTargets.note(goals: goals, level: .high) == nil)
    }

    @Test func theNoteSaysWhatChanged() {
        let goals = User.Goals(dailyCalories: 2200, dailyProtein: 160, weeklyWorkouts: 4, dailyCarbs: 250, dailyFats: 70)
        #expect(FuelTargets.note(goals: goals, level: .high) == "Push day: 50 g more carbs to train on. Protein and fat stay the same.")
        #expect(FuelTargets.note(goals: goals, level: .low) == "Recovery day: 37 g fewer carbs. Protein stays the same to help you recover.")
        #expect(FuelTargets.note(goals: goals, level: .moderate) == nil)
    }

    @Test func presetsSplitTheCalories() {
        let balanced = MacroSplit.balanced.targets(calories: 2000)
        #expect(balanced == FuelTargets(calories: 2000, protein: 150, carbs: 200, fats: 67))
        #expect(MacroSplit.endurance.detail == "20% protein, 55% carbs, 25% fat")
    }
}

struct FuelDayTests {
    @Test func groupsTodaysMealsByMealOfTheDay() {
        var breakfast = meal("2026-10-27T12:00:00.000Z", calories: 400, protein: 25)
        breakfast.mealType = .breakfast
        let lunch = meal("2026-10-27T16:00:00.000Z", calories: 600, protein: 40)
        let yesterday = meal("2026-10-26T16:00:00.000Z", calories: 900)

        let day = FuelDay(meals: [lunch, yesterday, breakfast], day: DayKey(rawValue: "2026-10-27")!, calendar: newYork)

        #expect(day.eaten.calories == 1000)
        #expect(day.eaten.protein == 65)
        #expect(day.byKind.map(\.kind) == [.breakfast, .lunch, .dinner, .snack])
        #expect(day.byKind[0].meals == [breakfast])
        #expect(day.byKind[1].meals == [lunch])
        #expect(day.byKind[2].meals.isEmpty)
    }

    @Test func aWeekIsSevenDaysEndingToday() {
        let week = FuelDay.week(meals: [meal("2026-10-21T16:00:00.000Z", calories: 300)],
                                ending: DayKey(rawValue: "2026-10-27")!, calendar: newYork)
        #expect(week.map(\.day.rawValue) == ["2026-10-21", "2026-10-22", "2026-10-23", "2026-10-24", "2026-10-25", "2026-10-26", "2026-10-27"])
        #expect(week.first?.eaten.calories == 300)
    }
}

struct GoalsDecodingTests {
    /// A session saved in the Keychain before carb and fat targets existed must still open.
    @Test func readsGoalsSavedBeforeMacroTargets() throws {
        let json = #"{"token":"t","user":{"_id":"u1","username":"Sam","email":"sam@example.com","goals":{"dailyCalories":2000,"dailyProtein":150,"weeklyWorkouts":5}}}"#
        let session = try JSONDecoder().decode(Session.self, from: Data(json.utf8))
        #expect(session.user.goals.dailyCarbs == nil)
        #expect(session.user.goals.fuelFollowsVerdict)
    }

    @Test func leavesOutMacroTargetsThatArentSet() throws {
        let data = try JSONEncoder().encode(User.Goals(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 5))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["dailyCarbs"] == nil)
        #expect(object["fuelFollowsVerdict"] as? Bool == true)
    }
}
