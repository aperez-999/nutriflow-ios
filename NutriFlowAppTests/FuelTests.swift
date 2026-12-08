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
        #expect(FuelTargets.note(goals: goals, level: .high) == "Push day: 50 g more carbs to train on.")
        #expect(FuelTargets.note(goals: goals, level: .low) == "Recovery day: 37 g fewer carbs.")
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

struct FuelAdviceTests {
    let targets = FuelTargets(calories: 2200, protein: 160, carbs: 250, fats: 70)

    @Test func anEmptyDaySplitsTheTargetsOverTheMealsLeft() {
        #expect(FuelAdvice.next(eaten: .zero, targets: targets, level: .moderate, hour: 8)
                == "Breakfast · 55 g protein · 85 g carbs · 25 g fat")
    }

    @Test func theMostLackingComesFirst() {
        let eaten = Nutrition(calories: 900, protein: 40, carbs: 100, fats: 30)
        #expect(FuelAdvice.next(eaten: eaten, targets: targets, level: .moderate, hour: 13)
                == "Lunch · 60 g protein · 75 g carbs · 20 g fat")
    }

    @Test func whatIsNearlyDoneIsLeftOut() {
        let eaten = Nutrition(calories: 1500, protein: 150, carbs: 120, fats: 50)
        #expect(FuelAdvice.next(eaten: eaten, targets: targets, level: .high, hour: 18) == "Dinner · 130 g carbs · 20 g fat")
        #expect(FuelAdvice.next(eaten: eaten, targets: targets, level: .high, hour: 22) == "Before bed · 130 g carbs · 20 g fat")
    }

    @Test func overAndOnTarget() {
        #expect(FuelAdvice.next(eaten: Nutrition(calories: 2500, protein: 170, carbs: 300, fats: 80), targets: targets, level: .moderate, hour: 20)
                == "Over by 300 kcal · keep it light")
        #expect(FuelAdvice.next(eaten: Nutrition(calories: 2150, protein: 158, carbs: 245, fats: 69), targets: targets, level: .moderate, hour: 20)
                == "On target for today")
    }
}

struct VerdictPercentTests {
    @Test func usesTheAccountsOwnPercentages() {
        let goals = User.Goals(dailyCalories: 2200, dailyProtein: 160, weeklyWorkouts: 4, dailyCarbs: 250, dailyFats: 70,
                               pushCarbBoost: 30, recoveryCarbCut: 10)
        #expect(FuelTargets.today(goals: goals, level: .high).carbs == 325)
        #expect(FuelTargets.today(goals: goals, level: .low).carbs == 225)
        #expect(FuelTargets.note(goals: goals, level: .low) == "Recovery day: 25 g fewer carbs.")
    }

    @Test func olderAccountsGetTheDefaults() throws {
        let json = #"{"dailyCalories":2000,"dailyProtein":150,"weeklyWorkouts":5}"#
        let goals = try JSONDecoder().decode(User.Goals.self, from: Data(json.utf8))
        #expect(goals.pushCarbBoost == 20)
        #expect(goals.recoveryCarbCut == 15)
    }
}

struct PlannedMealsTests {
    @Test func tomorrowsMealsDontCountToday() {
        let now = date("2026-10-27T18:00:00.000Z")
        let summary = DaySummary(
            meals: [meal("2026-10-27T16:00:00.000Z", calories: 500), meal("2026-10-28T16:00:00.000Z", calories: 900)],
            workouts: [], checkIns: [], goals: goals, now: now, calendar: newYork
        )
        #expect(summary.calories == 500)
        #expect(summary.readiness.factors.todayMeals == 1)
        #expect(summary.readiness.factors.averageCalories == 500)
    }
}

struct DiskCacheTests {
    let cache = DiskCache(directory: FileManager.default.temporaryDirectory.appending(path: "cache-tests-\(UUID().uuidString)"))
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "DiskCacheTests.\(UUID().uuidString)")!

    @Test func savesAndLoadsWithDates() {
        defer { cache.clear() }
        let meals = [meal("2026-10-27T16:00:00.000Z", calories: 640, protein: 38.5, id: "m1")]
        cache.save(meals, "meals")
        #expect(cache.load([Meal].self, "meals") == meals)
        #expect(cache.load([Meal].self, "workouts") == nil)
        cache.clear()
        #expect(cache.load([Meal].self, "meals") == nil)
    }

    /// The next launch opens on what the last one loaded, before the network answers.
    @Test func aStoreOpensOnTheCachedLogs() async throws {
        defer { cache.clear(); vault.delete() }
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        let server = StubServer { request in
            switch request.url?.path() {
            case "/api/diets": (200, Data("[\(TodayStoreTests.mealJSON)]".utf8))
            default: (200, Data("[]".utf8))
            }
        }
        let session = SessionStore(api: server.client, vault: vault, defaults: defaults)
        await TodayStore(session: session, cache: cache).load()

        let reopened = TodayStore(session: SessionStore(api: StubServer(status: 500, json: "{}").client, vault: vault, defaults: defaults),
                                  cache: cache)

        #expect(reopened.phase == .loaded)
        #expect(reopened.meals.map(\.foodName) == ["Rice bowl"])
    }

    @Test func plansAndConversationsRoundTrip() throws {
        defer { cache.clear() }
        let sessions = try #require(PlanParser.trainingSessions(in: planReply))
        let plan = SavedPlan.new(kind: .training, title: "Week", items: sessions)
        cache.save([plan], "plans")
        #expect(cache.load([SavedPlan].self, "plans")?.first?.items == plan.items)
    }
}

struct FuelNutrientTests {
    @Test func theSummaryShowsThreeAndKeepsOne() {
        #expect(FuelNutrient.list("") == [.protein, .carbs, .fat])
        #expect(FuelNutrient.list("fiber,nonsense,sodium") == [.fiber, .sodium])
        // A fourth pick takes the oldest one's place.
        #expect(FuelNutrient.toggling(.fiber, in: [.protein, .carbs, .fat]) == [.carbs, .fat, .fiber])
        #expect(FuelNutrient.toggling(.carbs, in: [.protein, .carbs, .fat]) == [.protein, .fat])
        #expect(FuelNutrient.toggling(.sugar, in: [.sugar]) == [.sugar])
    }
}
