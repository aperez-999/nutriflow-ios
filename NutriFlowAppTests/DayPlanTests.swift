import Foundation
import Testing
@testable import NutriFlowApp

struct DayPlanTests {
    private let goals = User.Goals(dailyCalories: 2400, dailyProtein: 160, weeklyWorkouts: 4)

    private func checkIn(sore: [BodyArea], minutes: Int?, energy: Int = 3) -> CheckIn {
        var checkIn = CheckIn.starting(on: DayKey(Date(timeIntervalSince1970: 1_800_000_000)))
        checkIn.soreAreas = sore
        checkIn.soreness = CheckIn.soreness(for: sore)
        checkIn.minutesAvailable = minutes
        checkIn.energy = energy
        return checkIn
    }

    @Test func soreLegsMeansUpperBody() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.legs], minutes: 45), level: .moderate, goals: goals)
        #expect(plan.session == "45 min upper body")
        #expect(plan.detail == "Moderate. Legs rests.")
    }

    @Test func soreUpperBodyMeansLowerBody() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.chest, .arms], minutes: 60), level: .high, goals: goals)
        #expect(plan.session == "60 min lower body")
        #expect(plan.detail == "Hard. Chest and arms rest.")
    }

    @Test func soreAllOverOrARecoveryDayIsEasy() {
        #expect(DayPlan.make(checkIn: checkIn(sore: [.legs, .back, .chest], minutes: 30), level: .high, goals: goals).session
                == "30 min easy walk or mobility")
        let low = DayPlan.make(checkIn: checkIn(sore: [], minutes: 45), level: .low, goals: goals)
        #expect(low.session == "45 min easy walk or mobility")
        #expect(low.detail == "Easy.")
    }

    @Test func noTimeIsARestDay() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.back], minutes: 0), level: .high, goals: goals)
        #expect(plan.session == "Rest day")
        #expect(plan.detail == "Back rests.")
    }

    @Test func nothingSoreTurnsFromTheLastWorkout() {
        let fresh = checkIn(sore: [], minutes: 45)
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, goals: goals, lastWorkout: "Leg day").session == "45 min upper body")
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, goals: goals, lastWorkout: "Push").session == "45 min lower body")
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, goals: goals).session == "45 min full body")
    }

    @Test func soreAreasSetTheSorenessTheScoreReads() {
        #expect(CheckIn.soreness(for: []) == 1)
        #expect(CheckIn.soreness(for: [.legs]) == 2)
        #expect(CheckIn.soreness(for: [.legs, .back, .chest]) == 4)
        #expect(CheckIn.soreness(for: BodyArea.allCases) == 5)
    }

    @Test func energyKeepsTheFivePointScale() {
        #expect(EnergyChoice.allCases.map(\.rating) == [2, 3, 4])
        #expect(EnergyChoice(rating: 1) == .low)
        #expect(EnergyChoice(rating: 5) == .high)
        #expect(TrainingTime(minutes: 90) == .long)
        #expect(TrainingTime(minutes: nil) == .medium)
    }

    @Test func aMoveChangesOnlyTheMeal() {
        let meal = Meal(id: "1", date: .now, mealType: .breakfast, foodName: "Oats", calories: 300, protein: 10, carbs: 50, fats: 6)
        let moved = MealChange(mealType: .lunch).applied(to: meal)
        #expect(moved.mealType == .lunch)
        #expect(moved.foodName == "Oats" && moved.calories == 300)
    }

    @Test func followUpsLeaveOutWhatWasAsked() {
        let chips = CoachAction.chips(from: ["How ready am I?", "Is whey fine?", "What about dinner?"], asked: [CoachAction.label(for: "How ready am I?")])
        #expect(chips == ["Is whey fine?", "What about dinner?"])
    }
}
