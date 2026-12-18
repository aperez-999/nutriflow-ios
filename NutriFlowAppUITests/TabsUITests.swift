import XCTest

/// Fuel, Coach and Library against a test backend. The coach test asks a real model for a
/// plan, so it needs the internet and can take a minute.
final class TabsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testFuelTargetsFollowTheVerdict() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Fuel")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.staticTexts["Today’s energy"].waitForExistence(timeout: 10))

        // A high-protein split of 2,000 kcal is 200 g protein. Nothing is logged, so it is a
        // recovery day, and the carbs come down.
        app.buttons["Edit targets"].tap()
        app.buttons["High protein"].tap()
        app.buttons["saveTargets"].tap()
        XCTAssertTrue(app.text(containing: "0 / 200 g").waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "Recovery day, 22 g fewer carbs").waitForExistence(timeout: 5))

        // Lunch's + opens the form on lunch.
        app.buttons["Add to lunch"].tap()
        XCTAssertTrue(app.staticTexts["Log a meal"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["mealKind"].label.hasSuffix("Lunch"))
        app.type("Rice bowl\n", into: app.textFields["search"])
        app.buttons["quickAdd"].tap()
        app.type("600", into: app.textFields["calories"])
        app.type("30", into: app.textFields["protein"])
        app.buttons["saveMeal"].tap()
        app.finishLogging()
        XCTAssertTrue(app.staticTexts["Rice bowl"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "30 / 200 g").exists)

        // The date opens a month to jump around in.
        app.buttons["openCalendar"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["monthCalendar"].waitForExistence(timeout: 5))
        app.buttons["Month before"].tap()
        XCTAssertTrue(app.buttons["calendarToday"].waitForExistence(timeout: 5), "Another month offers the way back")
        app.buttons["calendarToday"].tap()
        XCTAssertFalse(app.buttons["jumpToToday"].exists, "Back on today")

        // The summary swipes between rings and goal − food = remaining (once the toast over it goes).
        _ = app.descendants(matching: .any)["toast"].waitForNonExistence(timeout: 6)
        app.buttons["summaryPage-1"].tap()
        XCTAssertTrue(app.buttons["summaryPage-1"].isSelected)

        // More details: every nutrient, and fiber swapped onto the summary for protein.
        app.scrollTo(app.buttons["fuelOverview"]).tap()
        XCTAssertTrue(app.text(containing: "30 of 200 g").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Sodium"].exists)
        app.scrollTo(app.buttons["show-fiber"]).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["Fiber"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.text(containing: "30 / 200 g").exists, "Protein made way")
    }

    @MainActor func testCoachPlanLandsInLibraryAndLogs() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Coach")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Coach"].tap()
        XCTAssertTrue(app.text(containing: "Ask your coach").waitForExistence(timeout: 10))
        app.buttons["Plan my training week"].tap()
        XCTAssertTrue(app.staticTexts["Coach is thinking"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.text(containing: "Your week is ready").waitForExistence(timeout: 120))

        app.tabBars.buttons["Train"].tap()
        app.scrollTo(app.buttons["plans"]).tap()
        let plan = app.buttons.matching(NSPredicate(format: "label CONTAINS '0 of'")).firstMatch
        XCTAssertTrue(plan.waitForExistence(timeout: 10))
        plan.tap()
        let logButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Log '")).firstMatch
        XCTAssertTrue(logButton.waitForExistence(timeout: 5))
        let session = String(logButton.label.dropFirst("Log ".count))
        logButton.tap()
        XCTAssertTrue(app.staticTexts["Logged"].waitForExistence(timeout: 15))
        // The card says what it became, and links to it.
        XCTAssertTrue(app.text(containing: "Logged today").waitForExistence(timeout: 5))

        // "See on Today" goes there, and the session is today's workout.
        app.buttons["openLogged"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier == 'todayWorkout' AND label CONTAINS %@", session)).firstMatch.waitForExistence(timeout: 10))
    }
}
