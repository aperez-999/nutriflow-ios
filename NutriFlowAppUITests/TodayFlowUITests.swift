import XCTest

/// A first day in the app, against a test backend: the verdict, a check-in, a meal and a
/// workout, a delete, and new goals.
final class TodayFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testAFirstDay() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // Nothing logged: no score and no verdict, and checking in is the next step.
        XCTAssertTrue(app.buttons["fullCheckIn"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.text(containing: "Recovery day").exists)
        XCTAssertFalse(app.text(containing: "Readiness").exists)
        XCTAssertEqual(app.buttons["todayWorkout"].value as? String, "Not yet")

        // Check in: sore legs and 30 minutes make today's plan, shown before saving.
        app.buttons["fullCheckIn"].tap()
        let session = app.descendants(matching: .any)["planSession"]
        XCTAssertTrue(session.waitForExistence(timeout: 5))
        app.buttons["sore-legs"].tap()
        app.buttons["30 min"].tap()
        XCTAssertTrue(app.staticTexts["30 min upper body"].waitForExistence(timeout: 5), "Sore legs: the session is upper body")
        XCTAssertTrue(app.text(containing: "Legs rests.").exists)
        app.buttons["saveCheckIn"].tap()
        // The toast first, while it shows.
        XCTAssertTrue(app.text(containing: "Checked in").waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["todayPlan"].waitForExistence(timeout: 10), "Today leads with the plan")
        XCTAssertTrue(app.text(containing: "30 min upper body").exists)
        XCTAssertTrue(app.descendants(matching: .any)["greeting"].exists)
        // With the check-in done, the one button moves on to food; the check-in is under +.
        XCTAssertFalse(app.buttons["fullCheckIn"].exists)

        // One line per flow; a tap opens the facts behind it.
        app.scrollTo(app.buttons["plan-Recover"]).tap()
        XCTAssertTrue(app.text(containing: "Slept 7 h, energy OK, sore legs").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Edit check-in"].exists)
        app.swipeDown()

        // Log a meal by hand.
        app.todayAction("Log meal")
        app.type("Overnight oats\n", into: app.textFields["search"])
        app.buttons["quickAdd"].tap()
        app.type("450", into: app.textFields["calories"])
        app.type("22", into: app.textFields["protein"])
        app.buttons["saveMeal"].tap()
        app.finishLogging()
        // Today sums it up: what's left, and the meal ticked.
        XCTAssertTrue(app.text(containing: "450 of").waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'todayMeal-' AND value == 'Done'")).firstMatch.exists)
        app.scrollTo(app.buttons["plan-Fuel"]).tap()
        XCTAssertTrue(app.text(containing: "22 of 150 g protein").waitForExistence(timeout: 5))
        app.buttons["plan-Fuel"].tap()

        // Log a run the way it's written: a name and a line.
        app.todayAction("Log workout")
        app.writeNotebook("Morning run\nRun 30 min")
        XCTAssertTrue(app.text(containing: "30 min, about").waitForExistence(timeout: 5), "The calories follow the time")
        attach(app, "Log a run")
        app.buttons["saveNotebook"].tap()
        let workout = app.buttons.matching(NSPredicate(format: "identifier == 'todayWorkout' AND label CONTAINS 'Morning run, 30 min'")).firstMatch
        XCTAssertTrue(workout.waitForExistence(timeout: 10))

        // Raise the training goal by one session, from the open Train line.
        app.scrollTo(app.buttons["plan-Train"]).tap()
        app.scrollTo(app.buttons["Change weekly goal"]).tap()
        app.buttons["More training"].tap()
        app.buttons["saveGoals"].tap()
        XCTAssertTrue(app.text(containing: "/ 6 sessions").waitForExistence(timeout: 10))

        // Everything was saved to the account: it is all still there after a relaunch.
        app.launchArguments = []
        app.terminate()
        app.launch()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'todayWorkout' AND label CONTAINS 'Morning run'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "7 h").exists, "The check-in is still there")
        XCTAssertTrue(app.text(containing: "/ 6 sessions").exists)
    }

    /// Two taps: how you feel, then the time, and today's plan is on the page.
    @MainActor func testQuickCheckInEndsWithThePlan() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Quick")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        let fine = app.buttons["quickCheckIn-OK"]
        XCTAssertTrue(fine.waitForExistence(timeout: 10))
        fine.tap()
        let thirty = app.buttons["quickTime-30"]
        XCTAssertTrue(thirty.waitForExistence(timeout: 10), "How you feel is in: now the time")
        attach(app, "Quick check-in, the time")
        thirty.tap()
        let plan = app.descendants(matching: .any)["todayPlan"]
        XCTAssertTrue(plan.waitForExistence(timeout: 10))
        XCTAssertTrue(plan.label.contains("30 min"), plan.label)
        XCTAssertFalse(app.buttons["quickTime-30"].exists, "The card is done")
        attach(app, "Quick check-in, the plan")
    }
}
