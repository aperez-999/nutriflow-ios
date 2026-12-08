import XCTest

/// The small things of a day: water by the bottle, workouts read as a split in Library, a plan
/// asked for from Library, themes, and two-step sign-in's setting.
final class DailyDetailsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testWaterSplitsLibraryAndThemes() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Kai")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // Water from the bottle on Recover, before checking in: each tap is a cup.
        let recover = app.buttons["plan-Recover"]
        XCTAssertTrue(app.scrollTo(recover).waitForExistence(timeout: 10))
        recover.tap()
        let bottle = app.buttons["waterBottle"]
        XCTAssertTrue(app.scrollTo(bottle).waitForExistence(timeout: 5))
        bottle.tap()
        bottle.tap()
        XCTAssertTrue(app.text(containing: "2 of 8 cups").waitForExistence(timeout: 5))
        attach(app, "Water bottle")

        // The check-in starts with those cups and keeps them.
        app.scrollToTop()
        app.buttons["Check in"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSession"].waitForExistence(timeout: 5))
        app.buttons["saveCheckIn"].tap()
        XCTAssertTrue(app.buttons["saveCheckIn"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.scrollTo(recover).waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "2/8 cups").waitForExistence(timeout: 5))

        // Two workouts named like a split; Library reads them.
        for day in ["Upper", "Lower"] {
            app.scrollToTop()
            app.todayAction("Log workout")
            app.buttons[day].tap()
            XCTAssertEqual(app.textFields["workoutName"].value as? String, "\(day) body")
            app.buttons["saveWorkout"].tap()
            XCTAssertTrue(app.buttons["saveWorkout"].waitForNonExistence(timeout: 10))
        }
        app.tabBars.buttons["Library"].tap()
        XCTAssertTrue(app.staticTexts["splitProgram"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["splitProgram"].label, "Upper / Lower")
        attach(app, "Library")

        XCTAssertTrue(app.descendants(matching: .any)["thisWeek"].exists, "This week sums the sessions")

        // A tap on a past session opens it in the same form: five more minutes, more calories.
        let upper = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Upper body'")).firstMatch
        app.scrollTo(upper).tap()
        let length = app.staticTexts["value-Session length"]
        XCTAssertTrue(length.waitForExistence(timeout: 5))
        let lengthBefore = length.label
        let burned = app.staticTexts["workoutCalories"].label
        app.buttons["Five minutes more"].tap()
        XCTAssertNotEqual(length.label, lengthBefore)
        XCTAssertNotEqual(app.staticTexts["workoutCalories"].label, burned)
        attach(app, "Edit workout")
        app.buttons["saveEditedWorkout"].tap()
        XCTAssertTrue(app.buttons["saveEditedWorkout"].waitForNonExistence(timeout: 10))
        app.scrollToTop()

        // No plans yet: one tap asks the coach for one.
        app.buttons["askTrainingPlan"].tap()
        XCTAssertTrue(app.text(containing: "Plan my training week").waitForExistence(timeout: 10))

        // Themes in Settings; the holiday one only shows in its season.
        app.tabBars.buttons["Profile"].tap()
        app.buttons["settings"].tap()
        let ocean = app.buttons["theme-ocean"]
        XCTAssertTrue(app.scrollTo(ocean).waitForExistence(timeout: 5))
        ocean.tap()
        XCTAssertTrue(ocean.isSelected)
        let month = Calendar.current.component(.month, from: .now)
        XCTAssertEqual(app.buttons["theme-holiday"].exists, month == 12 || month == 1)
        attach(app, "Themes")

        // Two-step sign-in needs a confirmed email first.
        app.scrollTo(app.buttons["twoStep"]).tap()
        XCTAssertTrue(app.text(containing: "Confirm your email first").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["twoStepAction"].isEnabled)
    }
}
