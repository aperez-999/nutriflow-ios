import XCTest

/// Patterns, from Profile: a new account has too few days, and says how many it has.
final class PatternsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testPatternsWaitForEnoughDays() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Patterns")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["patternsSetting"]).tap()
        let empty = app.staticTexts["noPatterns"]
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        XCTAssertTrue(empty.label.hasPrefix("0 days logged so far"), empty.label)
        attach(app, "Patterns, new account")
    }
}
