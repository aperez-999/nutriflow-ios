import Foundation
import Testing
@testable import NutriFlowApp

struct SplitTests {
    private func workout(_ name: String, _ type: Workout.Kind = .strength) -> Workout {
        Workout(id: name, date: .now, type: type, workoutName: name, duration: 60, caloriesBurned: 300)
    }

    @Test func daysAreReadFromTheName() {
        #expect(SplitDay(workout("Push day")) == .push)
        #expect(SplitDay(workout("Pull, heavy rows")) == .pull)
        #expect(SplitDay(workout("Leg day")) == .legs)
        #expect(SplitDay(workout("Upper body")) == .upper)
        #expect(SplitDay(workout("Chest and back")) == .chestBack)
        #expect(SplitDay(workout("Shoulders & arms")) == .shouldersArms)
        #expect(SplitDay(workout("Full body circuit")) == .fullBody)
        #expect(SplitDay(workout("5 km run", .cardio)) == .cardio)
        #expect(SplitDay(workout("Climbing", .sports)) == nil)
    }

    @Test func programsAreFoundFromTheDays() {
        #expect(SplitProgram(days: [.push, .pull, .legs, .push]) == .ppl)
        #expect(SplitProgram(days: [.upper, .lower, .upper]) == .upperLower)
        #expect(SplitProgram(days: [.chestBack, .shouldersArms, .legs]) == .arnold)
        #expect(SplitProgram(days: [.chest, .back, .arms, .legs]) == .bodyPart)
        #expect(SplitProgram(days: [.fullBody, .cardio, .fullBody]) == .fullBody)
        #expect(SplitProgram(days: [.push, .cardio]) == nil)
    }
}

struct ThemeTests {
    private func day(_ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 12))!
    }

    @Test func seasonalThemesOnlyInSeason() {
        #expect(AppTheme.halloween.isAvailable(on: day(10, 15)))
        #expect(!AppTheme.halloween.isAvailable(on: day(11, 2)))
        #expect(AppTheme.holiday.isAvailable(on: day(12, 7)))
        #expect(AppTheme.holiday.isAvailable(on: day(1, 6)), "Holiday runs over New Year")
        #expect(!AppTheme.holiday.isAvailable(on: day(1, 7)))
        #expect(AppTheme.ocean.isAvailable(on: day(7, 1)))
        #expect(!AppTheme.available(on: day(7, 1)).contains(.valentine))
    }

    @Test func aThemeOutOfSeasonFallsBackToPlain() {
        #expect(AppTheme.current("Halloween", on: day(12, 7)) == .plain)
        #expect(AppTheme.current("Holiday", on: day(12, 7)) == .holiday)
        #expect(AppTheme.current("nonsense") == .plain)
    }
}

struct AccountDetailTests {
    @Test func memberSinceComesFromTheId() {
        let json = #"{"_id":"65a1b2c30000000000000000","username":"Sam","email":"s@e.com","goals":{"dailyCalories":2000,"dailyProtein":150,"weeklyWorkouts":4}}"#
        let user = try! JSONDecoder().decode(User.self, from: Data(json.utf8))
        #expect(user.memberSince == Date(timeIntervalSince1970: 0x65a1b2c3))
        #expect(user.twoFactor == false)
    }
}

struct WorkoutCalorieTests {
    @Test func restingIsLeftOut() {
        #expect(WorkoutCalories.fromMET(1, minutes: 60, kg: 80) == 0)
        #expect(WorkoutCalories.fromMET(2.5, minutes: 60, kg: 80).rounded() == 120)
    }

    @Test func liftingDaysNameASplit() {
        let names = ["Push day", "Pull day", "Legs day", "Upper body", "Lower body", "Full body", "Chest & back", "Shoulders & arms", "Arms"].map {
            SplitDay(Workout(id: $0, date: .now, type: .strength, workoutName: $0, duration: 60, caloriesBurned: 0))
        }
        #expect(names == [.push, .pull, .legs, .upper, .lower, .fullBody, .chestBack, .shouldersArms, .arms])
    }
}
