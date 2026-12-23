import XCTest

/// "Up next" on Today: empty for a new account, then a plate from yesterday, logged in one tap.
final class NextMealUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testUpNextLogsAPlateYouHad() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        guard Calendar.current.component(.hour, from: .now) < 22 else {
            throw XCTSkip("Late at night every meal has passed.")
        }
        let (name, email) = uniqueAccount("Next")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        XCTAssertTrue(app.buttons["fullCheckIn"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.text(containing: "Up next").exists, "Nothing to pick from yet, so no section")

        // Yesterday's dinner.
        app.tabBars.buttons["Fuel"].tap()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let yesterdayButton = app.buttons[yesterday.formatted(date: .complete, time: .omitted)]
        if !yesterdayButton.exists { app.buttons["Week before"].tap() }
        yesterdayButton.tap()
        app.buttons["Add to dinner"].tap()
        app.quickAddInOpenForm("Chicken rice bowl", calories: "620", protein: "45")

        app.tabBars.buttons["Today"].tap()
        let upNext = app.scrollTo(app.descendants(matching: .any)["upNext"])
        XCTAssertTrue(upNext.waitForExistence(timeout: 10))
        XCTAssertTrue(upNext.label.contains("Chicken rice bowl"), upNext.label)
        XCTAssertTrue(upNext.label.contains("620 kcal, 45 g protein"), upNext.label)
        attach(app, "Up next, a plate from yesterday")

        // Why this one: the coach is asked, in a new chat.
        app.buttons["whyUpNext"].tap()
        XCTAssertTrue(app.text(containing: "Why is chicken rice bowl a good").waitForExistence(timeout: 10))
        attach(app, "Up next, asked the coach why")
        app.tabBars.buttons["Today"].tap()
        app.scrollTo(app.buttons["logUpNext"])

        // "Log it" opens the plate first: nothing is logged until it's checked.
        app.buttons["logUpNext"].tap()
        let logPlate = app.buttons["logPlate"]
        XCTAssertTrue(logPlate.waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any)["plateTotal"].label.contains("620 kcal"))
        app.buttons["More Chicken rice bowl"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["plateTotal"].label.contains("775 kcal"),
                      app.descendants(matching: .any)["plateTotal"].label)
        attach(app, "Up next, the plate before logging")
        logPlate.tap()
        XCTAssertTrue(app.text(containing: "logged").waitForExistence(timeout: 10))
        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.staticTexts["Chicken rice bowl"].waitForExistence(timeout: 10), "Logged today")

        // A favorite: held in Recent, then kept under Favorites.
        app.tabBars.buttons["Today"].tap()
        app.todayAction("Log meal")
        app.buttons["Recent"].tap()
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken rice bowl'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.press(forDuration: 1)
        app.buttons["Favorite"].tap()
        app.buttons["Favorites"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 5), "Under Favorites")
        XCTAssertFalse(app.staticTexts["historyEmpty"].exists)
        attach(app, "Log a meal, favorites")
    }
}
