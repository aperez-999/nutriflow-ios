import Foundation
import Testing
@testable import NutriFlowApp

/// The app and the website must give the same readiness for the same logs. The fixtures are
/// the website's own answers (scripts/readiness-fixtures.mjs); regenerate them when the formula changes.
struct ReadinessParityTests {
    struct Fixtures: Decodable {
        let timeZone: String
        let scenarios: [Scenario]
    }

    struct Scenario: Decodable {
        struct MealInput: Decodable { let date: Date; let calories: Double; let protein: Double }
        struct WorkoutInput: Decodable { let date: Date; let duration: Double; let intensity: Workout.Intensity? }
        struct CheckInInput: Decodable {
            let sleepHours: Double; let energy: Int; let soreness: Int; let waterCups: Int
            let hrvChange: Double?; let restingHrChange: Double?
        }
        struct Expected: Decodable {
            let score: Int
            let level: Readiness.Level
            let shortRecommendation: String
            let recommendations: [String]
            let factors: Readiness.Factors
        }

        let name: String
        let now: Date
        let meals: [MealInput]
        let workouts: [WorkoutInput]
        let checkIn: CheckInInput?
        let expected: Expected
    }

    private final class BundleToken {}

    let fixtures: Fixtures

    init() throws {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: "readiness-parity", withExtension: "json"))
        fixtures = try APIClient.decoder.decode(Fixtures.self, from: Data(contentsOf: url))
    }

    @Test func matchesTheWebsite() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: fixtures.timeZone))
        #expect(fixtures.scenarios.count > 60)
        for scenario in fixtures.scenarios {
            check(scenario, calendar: calendar)
        }
    }

    private func check(_ scenario: Scenario, calendar: Calendar) {
        let day = DayKey(scenario.now, calendar: calendar)

        let readiness = Readiness(
            meals: scenario.meals.enumerated().map { index, meal in
                Meal(id: "m\(index)", date: meal.date, mealType: .lunch, foodName: "Food",
                     calories: meal.calories, protein: meal.protein, carbs: 0, fats: 0)
            },
            workouts: scenario.workouts.enumerated().map { index, workout in
                Workout(id: "w\(index)", date: workout.date, type: .strength, workoutName: nil,
                        duration: workout.duration, caloriesBurned: 0, intensity: workout.intensity)
            },
            checkIn: scenario.checkIn.map {
                CheckIn(dayKey: day, sleepHours: $0.sleepHours, energy: $0.energy, soreness: $0.soreness, waterCups: $0.waterCups,
                        hrvChange: $0.hrvChange, restingHrChange: $0.restingHrChange)
            },
            now: scenario.now,
            calendar: calendar
        )

        let name = Comment(rawValue: scenario.name)
        #expect(readiness.factors == scenario.expected.factors, name)
        #expect(readiness.score == scenario.expected.score, name)
        #expect(readiness.level == scenario.expected.level, name)
        #expect(readiness.recommendations == scenario.expected.recommendations, name)
        #expect(readiness.shortRecommendation == scenario.expected.shortRecommendation, name)
    }

    @Test func coversEveryVerdict() {
        let levels = Set(fixtures.scenarios.map(\.expected.level))
        #expect(levels == [.high, .moderate, .low])
    }
}

struct BodyScoreTests {
    @Test func aGreatMorningScoresFull() {
        let checkIn = CheckIn(dayKey: DayKey(.now), sleepHours: 8, energy: 5, soreness: 1, waterCups: 8)
        #expect(Readiness.bodyScore(checkIn) == 100)
    }

    @Test func noCheckInHasNoBodyScore() {
        #expect(Readiness.bodyScore(nil) == nil)
    }

    @Test func roundsLikeJavaScript() {
        #expect(jsRound(2.5) == 3)
        #expect(jsRound(-2.5) == -2)
        #expect(jsRound(2.49) == 2)
    }
}
