import Foundation
import Testing
@testable import NutriFlowApp

/// Last week in numbers, and the one thing it points at.
struct WeekReviewTests {
    let goals = User.Goals(dailyCalories: 2200, dailyProtein: 150, weeklyWorkouts: 4)
    /// A Wednesday; with weeks starting Monday, last week is Nov 30 to Dec 6.
    let today = DayKey(rawValue: "2026-12-09")!

    func day(_ key: String, hour: Int = 12) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: DayKey(rawValue: key)!.startDate())!
    }

    func meal(_ key: String, _ kind: Meal.Kind, kcal: Double, protein: Double) -> Meal {
        Meal(id: UUID().uuidString, date: day(key), mealType: kind, foodName: "Food", calories: kcal, protein: protein, carbs: 0, fats: 0)
    }

    func lift(_ key: String, kg: Double) -> Workout {
        Workout(id: key, date: day(key, hour: 18), type: .strength, workoutName: "Push", duration: 60, caloriesBurned: 250,
                exercises: [.init(name: "Bench Press", sets: [.init(weightKg: kg, reps: 5)])])
    }

    func review(meals: [Meal] = [], workouts: [Workout] = [], checkIns: [CheckIn] = [], weighIns: [WeighIn] = []) -> WeekReview {
        WeekReview(meals: meals, workouts: workouts, checkIns: checkIns, weighIns: weighIns, goals: goals,
                   weekStart: .monday, today: today, us: false)
    }

    @Test func theWeekBeforeThisOne() {
        let week = review()
        #expect(week.start.rawValue == "2026-11-30" && week.end.rawValue == "2026-12-06")
        #expect(week.period == "Nov 30 to Dec 6")
        #expect(!week.isWorthShowing)
    }

    @Test func trainingAgainstTheWeekBefore() {
        let week = review(workouts: [lift("2026-11-24", kg: 60), lift("2026-12-01", kg: 60), lift("2026-12-03", kg: 62.5),
                                     lift("2026-12-08", kg: 70)])
        let training = week.lines.first { $0.label == "Training" }
        #expect(training?.value == "2 sessions, 2 h")
        #expect(training?.change == "1 more session than the week before")
        #expect(week.lifts == ["Bench Press, 60 to 62.5 kg"], "this week's 70 doesn't count yet")
        #expect(week.next?.text == "2 of the 4 sessions you aim for.")
    }

    @Test func proteinShortPointsAtTheLightestMeal() {
        let days = ["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03"]
        let meals = days.flatMap { [meal($0, .breakfast, kcal: 400, protein: 12), meal($0, .dinner, kcal: 1400, protein: 90)] }
        let week = review(meals: meals, workouts: (0..<4).map { lift(["2026-11-30", "2026-12-01", "2026-12-02", "2026-12-04"][$0], kg: 50) })
        #expect(week.lines.first { $0.label == "Food" }?.value == "4 of 7 days, about 1,800 kcal a day")
        #expect(week.lines.first { $0.label == "Protein" }?.value == "0 of 4 days near 150 g")
        #expect(week.next?.text == "Protein was short on 4 days. Breakfast averaged 12 g.")
        #expect(week.next?.question == "Help me get more protein at breakfast")
    }

    @Test func weightAndSleep() {
        let week = review(checkIns: [CheckIn(dayKey: DayKey(rawValue: "2026-12-01")!, sleepHours: 6, energy: 3, soreness: 2, waterCups: 4),
                                     CheckIn(dayKey: DayKey(rawValue: "2026-12-02")!, sleepHours: 7, energy: 3, soreness: 2, waterCups: 4)],
                          weighIns: [WeighIn(dayKey: DayKey(rawValue: "2026-11-30")!, kg: 80.4), WeighIn(dayKey: DayKey(rawValue: "2026-12-05")!, kg: 79.8)])
        #expect(week.lines.first { $0.label == "Weight" }?.value == "80.4 to 79.8 kg")
        #expect(week.lines.first { $0.label == "Weight" }?.change == "0.6 kg down")
        #expect(week.lines.first { $0.label == "Sleep" }?.value == "6 h 30 min a night")
    }

    @Test func onTodayForTwoDays() {
        #expect(WeekReview.showsOnToday(today: DayKey(rawValue: "2026-12-07")!, weekStart: .monday))
        #expect(WeekReview.showsOnToday(today: DayKey(rawValue: "2026-12-08")!, weekStart: .monday))
        #expect(!WeekReview.showsOnToday(today: today, weekStart: .monday))
        #expect(WeekReview.showsOnToday(today: DayKey(rawValue: "2026-12-06")!, weekStart: .sunday))
    }
}
