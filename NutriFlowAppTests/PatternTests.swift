import Foundation
import Testing
@testable import NutriFlowApp

struct PatternTests {
    let today = DayKey(rawValue: "2026-12-09")!
    let targets = FuelTargets(goals: goals)  // 2,000 kcal, 150 g protein

    private func day(_ offset: Int) -> DayKey { today.adding(days: -offset) }

    private func food(_ day: DayKey, kcal: Double, protein: Double, kind: Meal.Kind = .lunch) -> Meal {
        var meal = meal("\(day.rawValue)T17:00:00.000Z", calories: kcal, protein: protein)
        meal.mealType = kind
        return meal
    }

    private func checkIn(_ day: DayKey, sleep: Double = 7.5, energy: Int = 3) -> CheckIn {
        CheckIn(dayKey: day, sleepHours: sleep, energy: energy, soreness: 1, waterCups: 4)
    }

    @Test func aDayIsItsFoodsTrainingAndTheNextMorning() throws {
        let facts = DayFacts.days(meals: [food(day(1), kcal: 600, protein: 40, kind: .breakfast), food(day(1), kcal: 900, protein: 60),
                                          food(today, kcal: 500, protein: 30)],
                                  workouts: [workout("\(day(1).rawValue)T17:00:00.000Z")],
                                  checkIns: [checkIn(day(1), sleep: 6), checkIn(today, energy: 5)], today: today)
        let one = try #require(facts.first)
        #expect(facts.count == 1, "Today isn't over")
        #expect(one.calories == 1500)
        #expect(one.hadBreakfast && one.trained)
        #expect(one.sleepHours == 6)
        #expect(one.nextEnergy == 5)
    }

    @Test func restDaysLowerOnProteinWithTheirDayCounts() throws {
        var meals: [Meal] = [], workouts: [Workout] = []
        for offset in 1...10 {
            let trained = offset.isMultiple(of: 2)
            meals.append(food(day(offset), kcal: 2000, protein: trained ? 150 : 110))
            if trained { workouts.append(workout("\(day(offset).rawValue)T17:00:00.000Z")) }
        }
        let found = Pattern.find(in: DayFacts.days(meals: meals, workouts: workouts, checkIns: [], today: today), targets: targets)
        let rest = try #require(found.first { $0.id == .restProtein })
        #expect(rest.headline == "Rest days run 40 g lower on protein")
        #expect(rest.detail == "110 g on 5 days off, 150 g on 5 days training")
    }

    @Test func nothingFromTooFewDaysOrASmallGap() {
        let few = (1...6).map { food(day($0), kcal: 2000, protein: $0 <= 3 ? 150 : 100) }
        let workouts = (1...3).map { workout("\(day($0).rawValue)T17:00:00.000Z") }
        #expect(Pattern.find(in: DayFacts.days(meals: few, workouts: workouts, checkIns: [], today: today), targets: targets).isEmpty,
                "3 days on each side")
        let close = (1...10).map { food(day($0), kcal: 2000, protein: $0.isMultiple(of: 2) ? 150 : 140) }
        let trained = (1...10).filter { $0.isMultiple(of: 2) }.map { workout("\(day($0).rawValue)T17:00:00.000Z") }
        #expect(!Pattern.find(in: DayFacts.days(meals: close, workouts: trained, checkIns: [], today: today), targets: targets)
            .contains { $0.id == .restProtein }, "10 g isn't worth saying")
    }

    @Test func proteinAndTheNextMorning() throws {
        var meals: [Meal] = [], checkIns: [CheckIn] = []
        for offset in 1...10 {
            let hit = offset <= 5
            meals.append(food(day(offset + 1), kcal: 2000, protein: hit ? 150 : 90))
            checkIns.append(checkIn(day(offset), energy: hit ? 4 : 3))
        }
        let found = Pattern.find(in: DayFacts.days(meals: meals, workouts: [], checkIns: checkIns, today: today), targets: targets)
        let protein = try #require(found.first { $0.id == .protein })
        #expect(protein.headline == "After days you hit your protein, you woke up with more energy")
        #expect(protein.detail == "4 against 3 out of 5, from 5 and 5 days")
    }

    @Test func twoWeeksCountTheDaysKeptAndCompare() {
        let start = day(7)
        var meals: [Meal] = []
        for offset in 1...21 {
            // Breakfast every day since the start, and on no day before it.
            let during = day(offset) >= start
            meals.append(food(day(offset), kcal: during ? 2000 : 2600, protein: 120, kind: during ? .breakfast : .lunch))
        }
        let days = DayFacts.days(meals: meals, workouts: [], checkIns: [], today: today)
        let trying = Experiment(kind: .breakfast, start: start)
        #expect(Experiment(stored: trying.stored) == trying)
        #expect(trying.dayNumber(today: today) == 8)
        #expect(!trying.isOver(today: today))
        let result = trying.summary(days: days, targets: targets, today: today)
        #expect(result.kept == 7 && result.counted == 7)
        #expect(result.outcome == "Within your calories 7 of 7 days, against 0 of 14 the two weeks before")
        #expect(trying.isOver(today: start.adding(days: 14)))
    }
}
