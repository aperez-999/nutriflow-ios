import Foundation
import Testing
import SwiftUI
import UIKit
@testable import NutriFlowApp

struct RhythmTests {
    func day(_ raw: String) -> DayKey { DayKey(rawValue: raw)! }
    func loggedMeal(_ raw: String) -> Meal { meal("\(raw)T16:00:00.000Z") }

    func rhythm(_ days: [String]) -> Rhythm {
        Rhythm(meals: days.map(loggedMeal), workouts: [], checkIns: [], today: day("2026-10-27"), calendar: newYork)
    }

    @Test func countsTheDaysLoggedOfTheLastSeven() {
        let today = day("2026-10-27")
        // 20 Oct is eight days back with today in, so it doesn't count.
        let some = rhythm(["2026-10-20", "2026-10-22", "2026-10-25", "2026-10-26", "2026-10-27"])
        #expect(some.daysOfLastSeven(today: today, calendar: newYork) == 4)
        #expect(some.daysThisMonth(today: today) == 5)
        #expect(rhythm([]).daysOfLastSeven(today: today, calendar: newYork) == 0)
    }

    @Test func aDayNotOverYetIsNotMissed() {
        let week = (20...26).map { "2026-10-\($0)" }
        #expect(rhythm(week).daysOfLastSeven(today: day("2026-10-27"), calendar: newYork) == 7)
    }

    @Test func checkInsAndWorkoutsCount() {
        let rhythm = Rhythm(meals: [], workouts: [workout("2026-10-25T15:00:00.000Z")], checkIns: [.starting(on: day("2026-10-26"))],
                            today: day("2026-10-27"), calendar: newYork)
        #expect(rhythm.daysOfLastSeven(today: day("2026-10-27"), calendar: newYork) == 2)
    }

    @Test func weeksStartOnMondayAndEndThisWeek() {
        let weeks = Rhythm.weeks(5, through: day("2026-10-28"), calendar: newYork)
        #expect(weeks.count == 5)
        #expect(weeks.allSatisfy { $0.count == 7 })
        #expect(weeks.last?.first == day("2026-10-26"), "The Monday of this week")
        #expect(weeks.first?.first == day("2026-09-28"))
        #expect(weeks.last?.last == day("2026-11-01"))
    }

    @Test func weeksCanStartOnSunday() {
        // 28 Oct 2026 is a Wednesday; its week from Sunday is 25 to 31 Oct.
        let weeks = Rhythm.weeks(2, through: day("2026-10-28"), startingOn: .sunday, calendar: newYork)
        #expect(weeks.last?.first == day("2026-10-25"))
        #expect(weeks.last?.last == day("2026-10-31"))
        #expect(weeks.first?.first == day("2026-10-18"))
        // A Sunday starts its own week, and a Monday-first week puts it last.
        #expect(WeekStart.sunday.start(of: day("2026-11-01"), calendar: newYork) == day("2026-11-01"))
        #expect(WeekStart.monday.start(of: day("2026-11-01"), calendar: newYork) == day("2026-10-26"))
    }
}

struct TextSizeTests {
    @Test func eachSizeIsItsOwnAndScalesEveryFont() {
        // Distinct at every phone setting, since it doesn't step the phone's size.
        #expect(TextSize.smaller.scale < TextSize.standard.scale)
        #expect(TextSize.standard.scale == 1)
        #expect(TextSize.larger.scale > TextSize.standard.scale)
        // Body text moves about two points, and headings move with it.
        #expect(NFFont.body.size * TextSize.smaller.scale < 15.5)
        #expect(NFFont.display.size * TextSize.smaller.scale < 41)
    }
}

struct TargetSuggestionTests {
    let goals = User.Goals(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 4)

    @Test func usesMifflinStJeorTheWeekAndTheGoal() throws {
        let body = User.Body(heightCm: 178, weightKg: 76, birthYear: 1998, sex: .male)
        var about = User.About()
        about.goal = "Build muscle"
        let suggestion = try #require(TargetSuggestion(body: body, goals: goals, about: about, year: 2026))
        // 10×76 + 6.25×178 − 5×28 + 5 = 1,737.5 at rest; ×1.55 = 2,693; +10% = 2,962.
        #expect(suggestion.calories == 2950)
        #expect(suggestion.protein == 135, "1.8 g per kg")
        #expect(suggestion.explanation == "About 1,740 kcal at rest, ×1.55 for 4 sessions a week, +10% to build muscle. Protein: 1.8 g per kg.")
    }

    @Test func losingFatEatsLessAndKeepsMoreProtein() throws {
        var about = User.About()
        about.goal = "Lose fat"
        let body = User.Body(heightCm: 165, weightKg: 68, birthYear: 1990, sex: .female)
        let suggestion = try #require(TargetSuggestion(body: body, goals: goals, about: about, year: 2026))
        // 680 + 1,031.25 − 180 − 161 = 1,370.25; ×1.55 ×0.8 = 1,699.
        #expect(suggestion.calories == 1700)
        #expect(suggestion.protein == 135, "2 g per kg, to the nearest 5")
    }

    @Test func needsHeightWeightAndAge() {
        #expect(TargetSuggestion(body: User.Body(heightCm: 178, weightKg: nil, birthYear: 1998), goals: goals, about: User.About()) == nil)
    }
}

struct WeekRecapTests {
    @Test func eachDayHasItsFuelAndTraining() {
        let now = date("2026-10-27T18:00:00.000Z")
        let recap = WeekRecap(meals: [meal("2026-10-27T16:00:00.000Z", calories: 900), meal("2026-10-25T16:00:00.000Z", calories: 1500)],
                              workouts: [workout("2026-10-26T15:00:00.000Z")],
                              goals: User.Goals(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 4),
                              now: now, calendar: newYork)
        #expect(recap.days.map(\.day.rawValue) == ["2026-10-21", "2026-10-22", "2026-10-23", "2026-10-24", "2026-10-25", "2026-10-26", "2026-10-27"])
        #expect(recap.days.last?.calories == 900)
        #expect(recap.days[4].calories == 1500)
        #expect(recap.days.map(\.trained) == [false, false, false, false, false, true, false])
        #expect(recap.workouts == 1)
        #expect(recap.logged == 3)
    }
}

struct ProfileModelTests {
    @Test func aPickedPhotoBecomesASmallSquare() throws {
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
        }
        let png = try #require(wide.pngData())
        let jpeg = try #require(ProfilePhoto.prepared(png))
        let image = try #require(UIImage(data: jpeg))
        #expect(image.size == CGSize(width: 256, height: 256))
        #expect(jpeg.count < 60_000)
        #expect(jpeg.starts(with: [0xFF, 0xD8, 0xFF]))
    }

    @Test func theAccountCarriesBodyPhotoAndInvites() throws {
        let json = #"{"_id":"u1","username":"Sam","email":"sam@example.com","goals":{"dailyCalories":2200,"dailyProtein":140,"weeklyWorkouts":4},"body":{"heightCm":178,"weightKg":76.5,"birthYear":1998,"sex":"male"},"avatarUpdatedAt":"2026-10-28T17:02:44.190Z"}"#
        let user = try JSONDecoder().decode(User.self, from: Data(json.utf8))
        #expect(user.body.weightKg == 76.5)
        #expect(user.body.sex == .male)
        #expect(user.avatarUpdatedAt != nil)

        let invites = try JSONDecoder().decode(Invites.self, from: Data(#"{"code":"ABCD2345","joined":2}"#.utf8))
        #expect(invites.link.absoluteString == "https://nutriflowdev.vercel.app/register?invite=ABCD2345")
    }
}
