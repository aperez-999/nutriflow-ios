import XCTest

/// Apple Health in the Simulator, with sample data (`-seedHealth`): a rough morning by the
/// heart numbers, 7.5 hours of sleep, and a run an hour ago. Turning Health on logs the run,
/// and the check-in arrives with sleep filled in and the heart numbers counted.
final class HealthFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testHealthFillsTheCheckInAndLogsTheWatchRun() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launchArguments.append("-seedHealth")
        app.launch()
        app.signUp(name: name, email: email)
        XCTAssertTrue(app.buttons["todayWorkout"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["todayWorkout"].value as? String, "Not yet", "Health is off until the user turns it on")

        // Turn it on in Settings. Apple asks the first time on this Simulator.
        app.tabBars.buttons["Profile"].tap()
        app.buttons["settings"].tap()
        app.scrollTo(app.switches["healthToggle"]).switches.firstMatch.tap()
        let turnOnAll = app.cells["UIA.Health.AuthSheet.AllCategoryButton"]
        if turnOnAll.waitForExistence(timeout: 5) {
            turnOnAll.tap()
            // Health's own sheet ends with Allow, below the list of types.
            app.scrollTo(app.buttons["UIA.Health.Allow.Button"]).tap()
        }
        // What came through is shown under the switch, so it's plain that access works.
        let reading = app.descendants(matching: .any)["healthReading"]
        XCTAssertTrue(app.text(containing: "Last night: 7 h 30 min asleep.").waitForExistence(timeout: 10), reading.label)

        // The run the "watch" recorded is on Today without being typed in.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'todayWorkout' AND label CONTAINS 'Run'")).firstMatch.waitForExistence(timeout: 15))

        // It opens on the notebook as a name and a time, and an edit keeps its own calories.
        app.buttons["todayWorkout"].tap()
        XCTAssertTrue(app.textViews["notebook"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["notebookSummary"].label.contains("about"), app.staticTexts["notebookSummary"].label)
        attach(app, "Edit a watch run")
        app.writeNotebook("\n333 kcal")
        XCTAssertTrue(app.text(containing: ", 333 kcal").waitForExistence(timeout: 5))
        app.buttons["saveNotebook"].tap()
        XCTAssertTrue(app.buttons["saveNotebook"].waitForNonExistence(timeout: 10))
        app.buttons["todayWorkout"].tap()
        XCTAssertTrue(app.text(containing: ", 333 kcal").waitForExistence(timeout: 5), "Saved with the calories written")
        app.buttons["saveNotebook"].tap()
        XCTAssertTrue(app.buttons["saveNotebook"].waitForNonExistence(timeout: 10))

        // The check-in: sleep already set, and the heart numbers shown and counted.
        app.buttons["fullCheckIn"].tap()
        let measured = app.descendants(matching: .any)["measuredNote"]
        XCTAssertTrue(measured.waitForExistence(timeout: 10))
        XCTAssertTrue(measured.label.contains("7 h 30 min asleep."), measured.label)
        // Samples from earlier runs stay in the Simulator's Health and move the month's average a
        // little, so the exact percentages can drift by a point.
        XCTAssertNotNil(measured.label.range(of: #"HRV 2\d% under your usual\."#, options: .regularExpression), measured.label)
        XCTAssertNotNil(measured.label.range(of: #"Resting heart rate \d bpm above your usual\."#, options: .regularExpression), measured.label)
        XCTAssertTrue(app.staticTexts["7.5 h"].exists, "Sleep filled in")
        app.buttons["saveCheckIn"].tap()

        // Saved, and the recover line has the sleep.
        XCTAssertTrue(app.buttons["saveCheckIn"].waitForNonExistence(timeout: 10))
        app.scrollTo(app.buttons["plan-Recover"])
        XCTAssertTrue(app.text(containing: "Slept 7.5 h").waitForExistence(timeout: 5))
    }
}
