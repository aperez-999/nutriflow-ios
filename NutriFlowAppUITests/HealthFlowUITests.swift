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
        app.scrollTo(app.switches["healthToggle"]).switches.firstMatch.tap()
        let turnOnAll = app.cells["UIA.Health.AuthSheet.AllCategoryButton"]
        if turnOnAll.waitForExistence(timeout: 5) {
            turnOnAll.tap()
            // Health's own sheet ends with Allow, below the list of types.
            app.scrollTo(app.buttons["UIA.Health.Allow.Button"]).tap()
        }
        XCTAssertTrue(app.text(containing: "it never writes to Health").waitForExistence(timeout: 10))

        // The run the "watch" recorded is on Today without being typed in.
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.text(containing: "from Apple Health").waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Run"].firstMatch.exists)

        // The check-in: sleep already set, and the heart numbers shown and counted.
        app.buttons["Check in"].tap()
        let measured = app.descendants(matching: .any)["measuredNote"]
        XCTAssertTrue(measured.waitForExistence(timeout: 10))
        XCTAssertTrue(measured.label.contains("7 h 30 min asleep."), measured.label)
        XCTAssertTrue(measured.label.contains("HRV 22% under your usual."), measured.label)
        XCTAssertTrue(measured.label.contains("Resting heart rate 7 bpm above your usual."), measured.label)
        XCTAssertTrue(app.staticTexts["7.5 h"].exists, "Sleep filled in")
        app.buttons["saveCheckIn"].tap()

        // Saved with the heart numbers, which now lead the advice.
        XCTAssertTrue(app.text(containing: "Checked in: 7.5 h sleep").waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "Your HRV is 22% under your usual").exists)
    }
}
