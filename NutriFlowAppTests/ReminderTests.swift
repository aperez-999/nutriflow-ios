import Foundation
import Testing
@testable import NutriFlowApp

struct ReminderPlanTests {
    // Tuesday 27 October 2026 in New York.
    let morning = date("2026-10-27T11:00:00.000Z")   // 7:00 am
    let evening = date("2026-10-28T00:30:00.000Z")   // 8:30 pm
    let today = DayKey(rawValue: "2026-10-27")!
    let all = ReminderPlan.Settings(enabled: Set(Reminder.allCases), minutes: [.checkIn: 7 * 60 + 30, .streak: 20 * 60, .weekly: 18 * 60])

    func rhythm(_ days: [String]) -> Rhythm {
        Rhythm(meals: days.map { meal("\($0)T16:00:00.000Z") }, workouts: [], checkIns: [], today: today, calendar: newYork)
    }

    @Test func plansAWeekAheadAndTheSundayRecap() {
        let plan = ReminderPlan(settings: all, rhythm: rhythm(["2026-10-25", "2026-10-26"]), checkedInToday: false, now: morning, calendar: newYork)
        #expect(plan.items.filter { $0.reminder == .checkIn }.count == 7)
        #expect(plan.items.filter { $0.reminder == .streak }.count == 7)
        let weekly = plan.items.filter { $0.reminder == .weekly }
        #expect(weekly.count == 1)
        #expect(weekly.first?.repeats == true)
        #expect(weekly.first?.when.weekday == 1)
        #expect(weekly.first?.when.hour == 18)
        #expect(plan.items.first { $0.id == "streak-2026-10-27" }?.when.hour == 20)
    }

    @Test func todaysStreakReminderKnowsTheStreak() throws {
        let plan = ReminderPlan(settings: all, rhythm: rhythm(["2026-10-24", "2026-10-25", "2026-10-26"]), checkedInToday: false, now: morning, calendar: newYork)
        let tonight = try #require(plan.items.first { $0.id == "streak-2026-10-27" })
        #expect(tonight.title.isEmpty)
        #expect(tonight.body == "Nothing logged today. Your streak is at 3 days.")
    }

    @Test func aMissedDayStillCountsTheStreak() throws {
        let plan = ReminderPlan(settings: all, rhythm: rhythm(["2026-10-24", "2026-10-25"]), checkedInToday: false, now: morning, calendar: newYork)
        let tonight = try #require(plan.items.first { $0.id == "streak-2026-10-27" })
        #expect(tonight.body == "Nothing logged today. Your streak is at 2 days.", "It reads 0 now, but logging today keeps the 2 days")
    }

    @Test func nothingForWhatIsAlreadyDone() {
        let plan = ReminderPlan(settings: all, rhythm: rhythm(["2026-10-26", "2026-10-27"]), checkedInToday: true, now: morning, calendar: newYork)
        #expect(!plan.items.contains { $0.id == "streak-2026-10-27" }, "Logged today")
        #expect(!plan.items.contains { $0.id == "checkIn-2026-10-27" }, "Checked in today")
        #expect(plan.items.contains { $0.id == "streak-2026-10-28" })
    }

    @Test func nothingInThePastAndOnlyWhatIsOn() {
        let plan = ReminderPlan(settings: all, rhythm: rhythm([]), checkedInToday: false, now: evening, calendar: newYork)
        #expect(!plan.items.contains { $0.id == "checkIn-2026-10-27" }, "7:30 has passed")
        #expect(!plan.items.contains { $0.id == "streak-2026-10-27" }, "8:00 pm has passed")

        let streakOnly = ReminderPlan.Settings(enabled: [.streak], minutes: all.minutes)
        let plan2 = ReminderPlan(settings: streakOnly, rhythm: rhythm([]), checkedInToday: false, now: morning, calendar: newYork)
        #expect(Set(plan2.items.map(\.reminder)) == [.streak])
        #expect(plan2.items.first?.body == "Nothing logged today.")
    }
}
