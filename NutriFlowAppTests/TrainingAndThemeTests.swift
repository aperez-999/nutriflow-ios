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
    @Test func liftingIsMeasuredAsAWholeSessionWithItsRests() {
        // 45 min of moderate lifting at 80 kg: (5 − 1) × 80 × 0.75 = 240, not a flat 8 a minute.
        #expect(WorkoutCalories.lifting(effort: .medium, minutes: 45, kg: 80).rounded() == 240)
        #expect(WorkoutCalories.lifting(effort: .low, minutes: 45, kg: 80) < WorkoutCalories.lifting(effort: .high, minutes: 45, kg: 80))
    }

    @Test func treadmillFollowsSpeedAndIncline() {
        let flat = WorkoutCalories.moving(kmh: 5.5, inclinePercent: 0, minutes: 30, kg: 75)
        let hill = WorkoutCalories.moving(kmh: 5.5, inclinePercent: 12, minutes: 30, kg: 75)
        // ACSM walking: 91.7 m/min → 9.2 ml/kg/min flat, 29 at 12% → about 103 and 326 kcal.
        #expect(abs(flat - 103) < 3)
        #expect(abs(hill - 326) < 5)
        // Running from 6.5 km/h costs more per minute than walking at the same speed would.
        #expect(WorkoutCalories.moving(kmh: 10, inclinePercent: 0, minutes: 30, kg: 75) > 300)
    }

    @Test func restingIsLeftOut() {
        #expect(WorkoutCalories.fromMET(1, minutes: 60, kg: 80) == 0)
        #expect(WorkoutCalories.fromMET(OtherActivity.yoga.met(.low), minutes: 60, kg: 80).rounded() == 120)
    }

    @Test func liftingDaysNameASplit() {
        let names = LiftingDay.allCases.map {
            SplitDay(Workout(id: $0.rawValue, date: .now, type: .strength, workoutName: $0.workoutName, duration: 60, caloriesBurned: 0))
        }
        #expect(names == [.push, .pull, .legs, .upper, .lower, .fullBody, .chestBack, .shouldersArms, .arms])
    }
}

struct WorkoutDraftTests {
    private let kg = 80.0

    @Test func aLoggedTreadmillWalkOpensAsItWasAndChangesOnlyWhatMoved() {
        var draft = WorkoutDraft()
        draft.setMode(.cardio)
        draft.pick(.treadmill)
        draft.incline = 12
        let new = draft.newWorkout(on: .now, kg: kg)
        #expect(new.activity == "Treadmill" && new.speedKmh == 5.5 && new.inclinePercent == 12)
        let logged = Workout(id: "w", date: .now, type: new.type, workoutName: new.workoutName, duration: new.duration,
                             caloriesBurned: new.caloriesBurned, intensity: new.intensity,
                             activity: new.activity, speedKmh: new.speedKmh, inclinePercent: new.inclinePercent)

        let start = WorkoutDraft(workout: logged, kg: kg)
        #expect(start.change(from: logged, start: start, kg: kg).isEmpty)

        var faster = start
        faster.kmh = 6
        let change = faster.change(from: logged, start: start, kg: kg)
        #expect(change.speedKmh == 6 && change.caloriesBurned != nil && change.inclinePercent == nil)

        var bike = start
        bike.pick(.bike)
        #expect(bike.change(from: logged, start: start, kg: kg).clearsSpeed)
    }

    @Test func aWatchNumberIsKeptAndMovesWithTheMinutes() {
        let logged = Workout(id: "w", date: .now, type: .strength, workoutName: "Push day", duration: 45, caloriesBurned: 360)
        var draft = WorkoutDraft(workout: logged, kg: kg)
        #expect(draft.usingOwn && draft.liftingDay == .push && draft.calories(kg: kg) == 360)
        draft.setMinutes(60)
        #expect(draft.calories(kg: kg) == 480)
    }

    @Test func sameAgainCopiesLengthEffortAndPace() {
        let last = Workout(id: "w", date: .now, type: .cardio, workoutName: "Treadmill", duration: 25, caloriesBurned: 200,
                           intensity: .high, activity: "Treadmill", speedKmh: 6, inclinePercent: 10)
        var draft = WorkoutDraft()
        draft.setMode(.cardio)
        draft.repeatLast(last)
        #expect(draft.minutes == 25 && draft.kmh == 6 && draft.incline == 10)
    }
}
