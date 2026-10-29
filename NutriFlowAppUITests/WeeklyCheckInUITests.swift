import XCTest

/// Fuel's newer parts: logging a weight for the weekly check-in, the same breakfast as
/// yesterday in one tap, and the check-in sheet's weight row.
final class WeeklyCheckInUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testWeightAndSameAsYesterday() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launchArguments += ["-units", "Metric"]
        app.launch()
        app.signUp(name: name, email: email)

        // The weekly check-in starts by learning: log a weight.
        app.tabBars.buttons["Fuel"].tap()
        app.scrollTo(app.buttons["logWeight"]).tap()
        app.type("76.4", into: app.textFields["weightField"])
        app.buttons["saveWeight"].tap()
        XCTAssertTrue(app.text(containing: "76.4 kg").waitForExistence(timeout: 10), "The trend shows the weight")
        XCTAssertTrue(app.text(containing: "In about two weeks").exists)
        XCTAssertTrue(app.text(containing: "1 of 6").exists)

        // Yesterday's breakfast, then the same again today in one tap.
        app.swipeDown(); app.swipeDown()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!.formatted(date: .complete, time: .omitted)
        if !app.buttons[yesterday].exists { app.buttons["Week before"].tap() }
        app.buttons[yesterday].tap()
        app.scrollTo(app.buttons["Add to breakfast"]).tap()
        app.quickAddInOpenForm("Overnight oats", calories: "450", protein: "22")
        XCTAssertTrue(app.staticTexts["Overnight oats"].waitForExistence(timeout: 10))
        app.scrollToTop()
        app.buttons["jumpToToday"].tap()
        app.scrollTo(app.buttons["sameAs-Breakfast"]).tap()
        XCTAssertTrue(app.staticTexts["Overnight oats"].waitForExistence(timeout: 10), "Logged today too")
        XCTAssertFalse(app.buttons["sameAs-Breakfast"].exists, "Breakfast is no longer empty")

        // The check-in keeps today's weight and can change it.
        app.tabBars.buttons["Today"].tap()
        app.buttons["Check in"].tap()
        XCTAssertEqual(app.textFields["checkInWeight"].value as? String, "76.4")
        app.clearAndType("76", into: app.textFields["checkInWeight"])
        app.buttons["saveCheckIn"].tap()
        XCTAssertTrue(app.buttons["Edit check-in"].waitForExistence(timeout: 10))
        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.text(containing: "Weight trend 76 kg").waitForExistence(timeout: 10), "The new weight replaced today’s")
    }
}
