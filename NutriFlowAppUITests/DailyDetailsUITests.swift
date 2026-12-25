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

        // Water on Recover's line, before checking in: each + is a cup.
        let recover = app.buttons["plan-Recover"]
        XCTAssertTrue(app.scrollTo(recover).waitForExistence(timeout: 10))
        let add = app.buttons["waterAdd"]
        add.tap()
        add.tap()
        add.tap()
        app.buttons["waterRemove"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["waterCups"].label.contains("2/8"),
                      app.descendants(matching: .any)["waterCups"].label)
        attach(app, "Water on Today")

        // The check-in starts with those cups and keeps them.
        app.scrollToTop()
        app.buttons["fullCheckIn"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSession"].waitForExistence(timeout: 5))
        app.buttons["saveCheckIn"].tap()
        XCTAssertTrue(app.buttons["saveCheckIn"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.scrollTo(recover).waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["waterCups"].label.contains("2/8"))

        // Two workouts named like a split; Train reads them.
        for day in ["Upper", "Lower"] {
            app.scrollToTop()
            app.todayAction("Log workout")
            app.writeNotebook("\(day) body\nSquat 3x5 @ 100")
            app.buttons["saveNotebook"].tap()
            XCTAssertTrue(app.buttons["saveNotebook"].waitForNonExistence(timeout: 10))
        }
        app.tabBars.buttons["Train"].tap()
        XCTAssertTrue(app.staticTexts["splitProgram"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["splitProgram"].label, "Training Upper / Lower")
        attach(app, "Train")

        XCTAssertTrue(app.descendants(matching: .any)["thisWeek"].exists, "This week sums the sessions")

        // A tap on a past session opens its page: a line added is saved with it.
        let upper = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Upper body'")).firstMatch
        app.scrollTo(upper).tap()
        app.writeNotebook("\nRow 3x10 @ 80")
        attach(app, "Edit workout")
        app.buttons["saveNotebook"].tap()
        XCTAssertTrue(app.buttons["saveNotebook"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.scrollTo(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Upper body' AND label CONTAINS 'Row'")).firstMatch).exists)

        // No plans yet: one tap asks the coach for one.
        app.scrollTo(app.buttons["plans"]).tap()
        app.buttons["Plan my week"].tap()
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
