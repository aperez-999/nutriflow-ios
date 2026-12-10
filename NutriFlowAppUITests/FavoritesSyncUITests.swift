import XCTest

/// Stars are kept on the account: signed out and in again, a starred food is still there.
final class FavoritesSyncUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testStarsComeBackFromTheAccount() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Stars")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Fuel"].tap()
        app.scrollTo(app.buttons["Add to dinner"]).tap()
        app.quickAddInOpenForm("Chicken rice bowl", calories: "620", protein: "45")

        app.tabBars.buttons["Today"].tap()
        app.todayAction("Log meal")
        app.buttons["Recent"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken rice bowl'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        app.buttons["Favorite"].tap()
        app.buttons["Favorites"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        sleep(2) // The star goes up to the account.

        app.signOut()
        XCTAssertTrue(app.secureTextFields["password"].waitForExistence(timeout: 10))
        app.type("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        app.dismissSavePassword()
        app.todayAction("Log meal")
        app.buttons["Favorites"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Back from the account")
        attach(app, "Favorites, after signing in again")
    }
}
