import Testing
@testable import NutriFlowApp

struct HardTomorrowTests {
    @Test func theEveningBeforeAHardDay() {
        #expect(NextMeal.training(workedOutToday: false, plansSession: false, time: nil, hour: 18, hardTomorrow: true) == .hardTomorrow)
        #expect(NextMeal.training(workedOutToday: false, plansSession: false, time: nil, hour: 11, hardTomorrow: true) == .none,
                "Only from 3 pm")
        #expect(NextMeal.training(workedOutToday: true, plansSession: false, time: nil, hour: 18, hardTomorrow: true) == .after,
                "Today's workout comes first")
        #expect(NextMeal.training(workedOutToday: false, plansSession: false, time: nil, hour: 18) == .none)
    }

    @Test func theCoachHearsHowTheTwoWeeksGo() {
        let today = DayKey(rawValue: "2026-12-09")!
        let trying = Experiment(kind: .breakfast, start: today.adding(days: -4))
        let line = trying.progress(days: [], targets: FuelTargets(goals: goals), today: today)
        #expect(line == "Log a breakfast every day. Day 5 of 14, nothing to count yet")
    }
}
