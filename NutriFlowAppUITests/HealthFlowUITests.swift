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
        XCTAssertTrue(app.staticTexts["Nothing logged yet today. Meals and workouts show up here."].waitForExistence(timeout: 10),
                      "Health is off until the user turns it on")

        // Turn it on in Me. Apple asks the first time on this Simulator.
        app.tabBars.buttons["Me"].tap()
        app.buttons["settings"].tap()
        app.scrollTo(app.switches["healthToggle"]).switches.firstMatch.tap()
        let turnOnAll = app.cells["UIA.Health.AuthSheet.AllCategoryButton"]
        if turnOnAll.waitForExistence(timeout: 5) {
            turnOnAll.tap()
            // Health's own sheet ends with Allow, below the list of types.
            app.scrollTo(app.buttons["UIA.Health.Allow.Button"]).tap()
        }
        XCTAssertTrue(app.text(containing: "NutriFlow only reads").waitForExistence(timeout: 10))

        // The run the "watch" recorded is on Today without being typed in.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.text(containing: "from Apple Health").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Run"].firstMatch.exists)

        // The check-in: sleep already set, and the heart numbers shown and counted.
        app.buttons["Check in"].tap()
        let measured = app.descendants(matching: .any)["measuredNote"]
        XCTAssertTrue(measured.waitForExistence(timeout: 10))
        XCTAssertTrue(measured.label.contains("7 h 30 min asleep."), measured.label)
        // Samples from earlier runs stay in the Simulator's Health and move the month's average a
        // little, so the exact percentages can drift by a point.
        XCTAssertNotNil(measured.label.range(of: #"HRV 2\d% under your usual\."#, options: .regularExpression), measured.label)
        XCTAssertNotNil(measured.label.range(of: #"Resting heart rate \d bpm above your usual\."#, options: .regularExpression), measured.label)
        XCTAssertTrue(app.staticTexts["7.5 h"].exists, "Sleep filled in")
        app.buttons["saveCheckIn"].tap()

        // Saved with the heart numbers, which now lead the advice.
        XCTAssertTrue(app.text(containing: "Your HRV is 2").waitForExistence(timeout: 10))
        app.buttons["readinessCard"].tap()
        XCTAssertTrue(app.text(containing: "Slept 7.5 h").waitForExistence(timeout: 5))
        XCTAssertTrue(app.text(containing: "% under your usual").exists)
        app.buttons["Close"].tap()
    }
}
