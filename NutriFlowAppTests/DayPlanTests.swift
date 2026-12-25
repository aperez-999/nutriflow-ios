import Foundation
import Testing
@testable import NutriFlowApp

struct DayPlanTests {

    private func checkIn(sore: [BodyArea], minutes: Int?, energy: Int = 3) -> CheckIn {
        var checkIn = CheckIn.starting(on: DayKey(Date(timeIntervalSince1970: 1_800_000_000)))
        checkIn.soreAreas = sore
        checkIn.soreness = CheckIn.soreness(for: sore)
        checkIn.minutesAvailable = minutes
        checkIn.energy = energy
        return checkIn
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func trained(_ name: String, daysAgo: Int) -> Workout {
        Workout(id: name + "\(daysAgo)", date: now.addingTimeInterval(Double(-daysAgo) * 86_400), type: .strength, workoutName: name,
                duration: 50, caloriesBurned: 0, intensity: .medium)
    }

    @Test func soreLegsMeansUpperBody() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.legs], minutes: 45), level: .moderate, now: now)
        #expect(plan.session == "Upper body, 45 min")
        #expect(plan.detail == "Moderate. Legs rests.")
        #expect(plan.focus == .upper)
    }

    @Test func soreUpperBodyMeansLowerBody() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.chest, .arms], minutes: 60), level: .high, now: now)
        #expect(plan.session == "Lower body, 60 min")
        #expect(plan.detail == "Hard. Chest and arms rest.")
    }

    @Test func tooMuchSoreIsMobilityAndTiredIsLighter() {
        let mobility = DayPlan.make(checkIn: checkIn(sore: [.legs, .back, .chest], minutes: 60), level: .high, now: now)
        #expect(mobility.session == "Mobility, 30 min")
        #expect(mobility.focus == nil)
        // Tired still trains, lighter: no more sending every tired day to a walk.
        let tired = DayPlan.make(checkIn: checkIn(sore: [], minutes: 45), level: .low, now: now)
        #expect(tired.session == "Full body, 45 min")
        #expect(tired.detail == "Easy, lighter than last time.")
    }

    @Test func noTimeIsARestDay() {
        let plan = DayPlan.make(checkIn: checkIn(sore: [.back], minutes: 0), level: .high, now: now)
        #expect(plan.session == "Rest day")
        #expect(plan.detail == "Back rests.")
        #expect(plan.isRest && plan.spoken == "a rest day")
    }

    @Test func nothingSoreTurnsFromTheLastWorkout() {
        let fresh = checkIn(sore: [], minutes: 45)
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, history: [trained("Leg day", daysAgo: 1)], now: now).session == "Upper body, 45 min")
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, history: [trained("Chest", daysAgo: 1)], now: now).session == "Lower body, 45 min")
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, now: now).session == "Full body, 45 min")
    }

    @Test func aSplitGoesOnToItsNextDay() {
        let fresh = checkIn(sore: [], minutes: 60)
        let history = [trained("Push", daysAgo: 3), trained("Pull", daysAgo: 1)]
        // Push, then pull: legs are next, whether the split is set or read from the workouts.
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, history: history, program: .ppl, now: now).focus == .legs)
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, history: history + [trained("Legs", daysAgo: 2)], now: now).focus == .legs)
        // Sore legs pass over leg day to the next one that leaves them alone.
        let sore = DayPlan.make(checkIn: checkIn(sore: [.legs], minutes: 60), level: .moderate, history: history, program: .ppl, now: now)
        #expect(sore.focus == .push)
        #expect(sore.spoken == "a 60 min push session")
        // With nothing trained yet, a split starts at its first day.
        #expect(DayPlan.make(checkIn: fresh, level: .moderate, program: .upperLower, now: now).focus == .upper)
    }

    @Test func aChoiceMadeOnTodayWins() {
        let sore = checkIn(sore: [.back], minutes: 45)
        let pull = DayPlan.make(checkIn: sore, level: .moderate, program: .ppl, choice: .day(.pull), now: now)
        #expect(pull.session == "Pull, 45 min")
        #expect(pull.detail == "Moderate. Back is sore, so go lighter.")
        let rest = DayPlan.make(checkIn: sore, level: .high, choice: .rest, now: now)
        #expect(rest.isRest)
        #expect(PlanChoice(rawValue: PlanChoice.day(.fullBody).rawValue) == .day(.fullBody))
        #expect(PlanChoice(rawValue: "rest") == .rest)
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
        let chips = CoachAction.chips(from: ["Plan my day", "Is whey fine?", "What about dinner?"], asked: [CoachAction.label(for: "Plan my day")])
        #expect(chips == ["Is whey fine?", "What about dinner?"])
    }
}

struct LabelPieceTests {
    private func portions(_ label: String, grams: Double, calories: Double) -> FoodPortions {
        FoodPortions(unit: "g", per100: Nutrition(calories: calories / grams * 100, protein: 0, carbs: 0, fats: 0),
                     serving: .init(label: label, amount: grams, nutrition: Nutrition(calories: calories, protein: 0, carbs: 0, fats: 0)))
    }

    @Test func aHalfBagelServingLogsAWholeBagel() {
        let half = portions("1/2 bagel (57 g)", grams: 57, calories: 150)
        let portion = half.defaultPortion(for: .us)
        #expect(portion.unit.name == "bagel")
        #expect(portion.unit.size == 114)
        #expect(half.nutrition(for: portion).calories.rounded() == 300)
    }

    @Test func twoSlicesOfferOneSliceButKeepTheServing() {
        let bread = portions("2 slices (56 g)", grams: 56, calories: 140)
        #expect(bread.defaultPortion(for: .metric).unit.kind == .serving)
        #expect(bread.units(for: .metric).contains { $0.name == "slice" && $0.size == 28 })
    }

    @Test func plainServingsStayAsTheyAre() {
        #expect(portions("1 bagel (95 g)", grams: 95, calories: 270).labelPiece == nil)
        #expect(portions("1 serving (95 g)", grams: 95, calories: 270).labelPiece == nil)
        #expect(portions("113 g", grams: 113, calories: 300).labelPiece == nil)
    }
}
