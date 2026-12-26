import Foundation
import Testing
@testable import NutriFlowApp

struct TrainingTodayTests {

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    /// Thursday 24 December 2026, noon UTC.
    private var thursday: Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 12))!
    }

    private func workout(_ name: String, daysAgo: Int) -> Workout {
        Workout(id: name + "\(daysAgo)", date: thursday.addingTimeInterval(Double(-daysAgo) * 86_400), type: .strength,
                workoutName: name, duration: 50, caloriesBurned: 0, intensity: .medium)
    }

    private func plan(_ titles: [String], made daysAgo: Int = 6) -> SavedPlan {
        SavedPlan(id: "plan-1", kind: .training, title: "Week", generatedAt: thursday.addingTimeInterval(Double(-daysAgo) * 86_400),
                  items: titles.map { PlanItem(fields: ["title": .string($0), "duration": .number(40)]) })
    }

    private func make(_ workouts: [Workout] = [], plan: SavedPlan? = nil, program: SplitProgram? = nil, goal: Int = 4) -> TrainingToday {
        TrainingToday.make(workouts: workouts, plan: plan, dayPlan: nil, program: program, weeklyGoal: goal,
                           weekStart: .monday, now: thursday, calendar: calendar)
    }

    @Test func readsTheDayFromAPlanTitle() {
        #expect(PlanItem(fields: ["title": .string("Tuesday: HIIT")]).weekday == 3)
        #expect(PlanItem(fields: ["title": .string("Tuesday: HIIT")]).planTitle == "HIIT")
        #expect(PlanItem(fields: ["title": .string("Thu - Legs")]).planTitle == "Legs")
        #expect(PlanItem(fields: ["title": .string("Push day")]).weekday == nil)
        #expect(PlanItem(fields: ["title": .string("Leg day"), "day": .string("Saturday")]).weekday == 7)
    }

    @Test func todaysSessionFromThePlan() {
        let today = make(plan: plan(["Monday: Upper", "Thursday: Legs", "Saturday: HIIT"]))
        #expect(today.state == .session(title: "Legs", minutes: 40, exercises: []))
        #expect(today.note == "From your plan")
    }

    @Test func aMissedSessionMovesToToday() {
        // Tuesday's HIIT was skipped and nothing was trained since: it moves to Thursday.
        let today = make([workout("Upper", daysAgo: 3)], plan: plan(["Monday: Upper", "Tuesday: HIIT", "Saturday: Legs"]))
        #expect(today.state == .session(title: "HIIT", minutes: 40, exercises: []))
        #expect(today.note == "Moved from Tuesday")
    }

    @Test func aSessionCaughtUpSinceIsNotMovedAgain() {
        // Trained Wednesday after missing Tuesday: today is a rest day in the plan, Saturday next.
        let today = make([workout("Upper", daysAgo: 3), workout("HIIT", daysAgo: 1)],
                         plan: plan(["Monday: Upper", "Tuesday: HIIT", "Saturday: Legs"]))
        #expect(today.state == .rest)
        #expect(today.next == "Next: Saturday, legs")
    }

    @Test func trainedTodaySaysWhatsNext() {
        let today = make([workout("Push", daysAgo: 0), workout("Legs", daysAgo: 2)], program: .ppl)
        #expect(today.state == .done(name: "Push"))
        #expect(today.next == "Next: pull")
    }

    @Test func withoutAPlanTheSplitGoesOn() {
        let today = make([workout("Push", daysAgo: 1), workout("Legs", daysAgo: 2)], program: .ppl)
        #expect(today.state == .session(title: "Pull", minutes: 45, exercises: []))
        #expect(today.note == "Next in your split")
    }

    @Test func theWeeksGoalInMeansRest() {
        let today = make([workout("Upper", daysAgo: 3), workout("Lower", daysAgo: 2)], goal: 2)
        #expect(today.state == .rest)
        #expect(today.note == "Your goal for the week is in")
    }
}
