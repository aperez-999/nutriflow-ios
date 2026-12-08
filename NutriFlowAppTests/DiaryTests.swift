import Foundation
import SwiftUI
import Testing
@testable import NutriFlowApp

struct WeightPlanTests {
    func energy(trend: Double, change: Double, suggestion: Int = 2000) -> EnergyBalance {
        let json = #"{"status":"ready","progress":{"weighIns":12,"foodDays":20,"spanDays":26,"needs":{"weighIns":6,"foodDays":10,"spanDays":10}},"trendKg":\#(trend),"weeklyChangeKg":\#(change),"expenditure":2550,"suggestion":{"calories":\#(suggestion),"weeklyRateKg":-0.5,"differs":true},"line":"x"}"#
        return try! JSONDecoder().decode(EnergyBalance.self, from: Data(json.utf8))
    }
    let now = date("2026-10-30T12:00:00.000Z")

    @Test func onTrackSaysWhenTheGoalArrives() throws {
        let plan = WeightPlan(energy: energy(trend: 80, change: -0.5), goalKg: 76, aboutGoal: nil, currentTarget: 2000, now: now, system: .metric)
        #expect(plan.direction == .lose)
        #expect(plan.status == .onTrack)
        #expect(plan.headline == "On track, −0.5 kg a week.")
        // 4 kg at 0.5 a week: 8 weeks.
        let arrival = try #require(plan.arrival)
        #expect(Calendar.current.dateComponents([.day], from: now, to: arrival).day == 56)
        #expect(plan.advice.first?.hasPrefix("At this pace you reach your goal around") == true)
    }

    @Test func notLosingSuggestsFewerCaloriesOrMoreWalking() {
        let plan = WeightPlan(energy: energy(trend: 80, change: 0.1, suggestion: 1950), goalKg: 75, aboutGoal: nil, currentTarget: 2400, now: now, system: .metric)
        #expect(plan.status == .offTrack)
        #expect(plan.headline == "Not losing yet.")
        #expect(plan.advice == ["Eat about 1,950 kcal a day (450 less than now).",
                                "Or add about 90 minutes of brisk walking a day. Small, steady changes stick."])
        #expect(plan.arrival == nil)
    }

    @Test func losingTooFastAsksForMoreFood() {
        let plan = WeightPlan(energy: energy(trend: 70, change: -1.2), goalKg: 60, aboutGoal: nil, currentTarget: 1500, now: now, system: .metric)
        #expect(plan.status == .tooFast)
        #expect(plan.advice.first?.hasPrefix("Eat about") == true)
        #expect(plan.advice.first?.contains("more a day") == true)
    }

    @Test func theGoalComesFromAboutYouWithoutAGoalWeight() {
        let gaining = WeightPlan(energy: energy(trend: 70, change: -0.3), goalKg: nil, aboutGoal: "Build muscle", currentTarget: 2600, now: now, system: .metric)
        #expect(gaining.direction == .gain)
        #expect(gaining.headline == "Going down, −0.3 kg a week.")
        let holding = WeightPlan(energy: energy(trend: 70, change: 0.1), goalKg: nil, aboutGoal: nil, currentTarget: 2600, now: now, system: .metric)
        #expect(holding.status == .onTrack)
        #expect(holding.headline == "Holding steady.")
    }

    @Test func learningUntilThereIsATrend() {
        let plan = WeightPlan(energy: nil, goalKg: 70, aboutGoal: nil, currentTarget: 2000, now: now)
        #expect(plan.status == .learning)
        #expect(plan.headline == "Still learning your trend.")
    }
}

struct MuscleTests {
    let library: ExerciseLibrary = {
        func exercise(_ slug: String, _ name: String, _ primary: [String], _ secondary: [String]) -> LibraryExercise {
            LibraryExercise(slug: slug, name: name, muscleGroup: "Legs", equipment: "Barbell", difficulty: "Intermediate",
                            primary: primary, secondary: secondary, summary: "", cues: [], videoUrl: nil)
        }
        return ExerciseLibrary(exercises: [
            exercise("squat", "Barbell Back Squat", ["quads", "glutes"], ["lowerBack"]),
            exercise("bench", "Bench Press", ["chest"], ["triceps", "shoulders"]),
            exercise("rdl", "Romanian Deadlift", ["hamstrings", "glutes"], ["lowerBack"]),
        ], filters: .init(muscleGroups: [], equipment: [], difficulty: []))
    }()

    @Test func findsExercisesByTheWordsPeopleUse() {
        #expect(library.exercise(named: "Squats 4x8")?.name == "Barbell Back Squat")
        #expect(library.exercise(named: "bench press")?.name == "Bench Press")
        #expect(library.exercise(named: "Monday - RDLs") == nil, "Abbreviations aren't guessed")
        #expect(library.exercise(named: "Morning run") == nil)
    }

    @Test func weighsMainMusclesOverHelpingOnes() {
        let load = library.muscleLoad(for: ["Back squat", "Romanian deadlift", "Morning run"])
        #expect(load.levels["glutes"] == 1, "Main in both")
        #expect(load.levels["quads"] == 0.5)
        #expect(load.levels["lowerBack"] == 0.5, "Helping in both: 0.5 + 0.5 of 2")
        #expect(load.exercises["glutes"] == 2)
    }

    @Test func theFigureParsesEveryMuscleAndNamesThem() {
        #expect(Anatomy.muscles.count == 16)
        #expect(Anatomy.muscles.allSatisfy { !$0.1.isEmpty })
        #expect(Anatomy.name("upperBack") == "Upper back")
        let chest = Anatomy.muscles.first { $0.0 == "chest" }!.1.boundingRect
        #expect(chest.minX < 60 && chest.maxX > 60, "Mirrored across the middle")
    }
}

struct StreakBadgeTests {
    @Test func theFlameGrowsWithTheStreak() {
        #expect(StreakBadge.Tier(1) == .spark)
        #expect(StreakBadge.Tier(3) == .flame)
        #expect(StreakBadge.Tier(7) == .week)
        #expect(StreakBadge.Tier(30) == .blaze)
    }
}

struct DiaryAmountTests {
    private func meal(grams: Double?, unit: String? = nil, portion: Portion? = nil) -> Meal {
        Meal(id: "m", date: .now, mealType: .lunch, foodName: "Food", calories: 100, protein: 0, carbs: 0, fats: 0,
             grams: grams, unit: unit, portion: portion.map(LoggedPortion.init))
    }

    @Test func theAmountReadsUnderTheFoodWithItsWeight() {
        UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
        defer { UserDefaults.standard.removeObject(forKey: UnitSystem.storageKey) }
        #expect(meal(grams: 130, portion: Portion(unit: .gram, quantity: 130)).amountText == "130 g")
        let bottle = PortionUnit(kind: .serving, name: "1 bottle (340 ml)", size: 340)
        #expect(meal(grams: 340, unit: "ml", portion: Portion(unit: bottle, quantity: 1)).amountText == "1 bottle (340 ml)")
        let cup = PortionUnit(kind: .measure, name: "cup, cooked", size: 158)
        #expect(meal(grams: 237, portion: Portion(unit: cup, quantity: 1.5)).amountText == "1.5 cups, cooked (237 g)")
        let unweighed = PortionUnit(kind: .serving, name: "1 bar", size: nil)
        #expect(meal(grams: nil, portion: Portion(unit: unweighed, quantity: 2)).amountText == "2 servings")
        #expect(meal(grams: 90).amountText == "90 g")
        #expect(meal(grams: nil).amountText == "1 serving", "Logged before amounts were kept")
    }
}

struct LoggedAmountTests {
    @Test func aWeighedFoodOpensAtItsWeightAndScalesFromIt() {
        UserDefaults.standard.set(UnitSystem.metric.rawValue, forKey: UnitSystem.storageKey)
        defer { UserDefaults.standard.removeObject(forKey: UnitSystem.storageKey) }
        let rice = Meal(id: "r", date: .now, mealType: .lunch, foodName: "White rice", calories: 351, protein: 7.3,
                        carbs: 76.1, fats: 0.8, grams: 270, unit: "g",
                        portion: LoggedPortion(Portion(unit: .gram, quantity: 270)))
        #expect(rice.startingPortion.description == "270 g")
        let half = rice.loggedPortions.nutrition(for: Portion(unit: .gram, quantity: 135))
        #expect(abs(half.calories - 175.5) < 0.5)
        // Kept only its weight (logged before portions were kept): still opens in grams.
        var older = rice
        older.portion = nil
        #expect(older.startingPortion.description == "270 g")
        #expect(abs(older.loggedPortions.nutrition(for: Portion(unit: .gram, quantity: 540)).calories - 702) < 0.5)
        // Nothing kept: one serving, and Edit asks for the amount.
        older.grams = nil
        #expect(!older.hasAmount)
        #expect(older.amountText == "1 serving")
    }
}

struct LegalDocumentTests {
    @Test func linksOpenTheAppsOwnPages() {
        #expect(LegalDocument.from(LegalDocument.privacy.url)?.title == "Privacy Policy")
        #expect(LegalDocument.from(LegalDocument.terms.url)?.title == "Terms of Service")
        #expect(LegalDocument.from(URL(string: "https://example.com/privacy")!) == nil, "Other links open as usual")
    }
}
