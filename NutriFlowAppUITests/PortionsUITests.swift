import XCTest

/// Logging with real portions: a USDA food in its household measure, switched to ounces, and a
/// meal described in words. Uses the test backend's live USDA search and AI estimate.
final class PortionsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testHouseholdMeasuresUnitsAndADescribedMeal() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // A plain food starts at its household measure, with what fits today.
        app.todayAction("Log meal")
        app.type("banana", into: app.textFields["search"])
        let banana = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana, raw'")).firstMatch
        XCTAssertTrue(banana.waitForExistence(timeout: 15))
        banana.tap()
        XCTAssertTrue(app.text(containing: "= 126 g").waitForExistence(timeout: 5), "1 banana is 126 g")
        XCTAssertTrue(app.text(containing: "Fits your day").exists)

        // In ounces, the same banana.
        app.buttons["portionUnit"].tap()
        app.buttons["Ounces"].tap()
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "4.5")
        XCTAssertTrue(app.text(containing: "= 128 g").exists)
        app.buttons["saveMeal"].tap()
        XCTAssertTrue(app.buttons["saveMeal"].waitForNonExistence(timeout: 10))
        app.finishLogging()

        // The diary says how much, beside its calories; opening it shows the same picker, in ounces.
        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.staticTexts["4.5 oz"].waitForExistence(timeout: 10), "The amount shows in the diary")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Banana'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Edit food"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "4.5")
        XCTAssertEqual(app.buttons["portionUnit"].label, "Unit, Ounces")
        attach(app, "Edit a logged food")
        app.buttons["Close"].tap()

        // Weighed in grams: the diary says exactly what to weigh out.
        app.tabBars.buttons["Today"].tap()
        app.todayAction("Log meal")
        app.type("chicken breast", into: app.textFields["search"])
        let chicken = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Chicken'")).firstMatch
        XCTAssertTrue(chicken.waitForExistence(timeout: 15))
        chicken.tap()
        app.buttons["portionUnit"].tap()
        app.buttons["Grams"].tap()
        app.clearAndType("130", into: app.textFields["portionAmount"])
        app.buttons["saveMeal"].tap()
        XCTAssertTrue(app.buttons["saveMeal"].waitForNonExistence(timeout: 10))
        app.finishLogging()
        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.staticTexts["130 g"].waitForExistence(timeout: 10), "Grams show under the food")
        attach(app, "Diary amounts")
        // Opening it keeps the grams it was entered in.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Edit food"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "130")
        attach(app, "Edit in grams")
        app.buttons["Close"].tap()
        // Again from Recent: the same 130 g, ready to change.
        app.tabBars.buttons["Today"].tap()
        app.todayAction("Log meal")
        let recent = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken'")).firstMatch
        XCTAssertTrue(recent.waitForExistence(timeout: 10))
        recent.tap()
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "130")
        XCTAssertTrue(app.buttons["saveMeal"].label.contains("130 g"), app.buttons["saveMeal"].label)
        app.buttons["Close"].tap()
        app.tabBars.buttons["Today"].tap()

        // Described in words: an estimate to check, then the form to log.
        app.todayAction("Log meal")
        app.buttons["describeMeal"].tap()
        app.type("two scrambled eggs and a slice of toast", into: app.textViews["describeText"].exists ? app.textViews["describeText"] : app.textFields["describeText"])
        app.buttons["estimateMeal"].tap()
        XCTAssertTrue(app.staticTexts["Estimate"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.text(containing: "Total").exists)
        // Each item reads "<amount> g, <calories> kcal" (or oz): plain numbers, nothing left over.
        let amount = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", #"^\d+(\.\d)? (g|oz), \d+ kcal$"#)).firstMatch
        XCTAssertTrue(amount.exists, "An item's amount reads plainly")
        app.buttons["useEstimate"].tap()
        XCTAssertTrue(app.text(containing: "An estimate.").waitForExistence(timeout: 5))
        app.buttons["editNumbers"].tap()
        let calories = app.textFields["calories"].value as? String ?? ""
        XCTAssertGreaterThan(Int(calories) ?? 0, 100, "The totals filled the form")
        app.buttons["saveMeal"].tap()
        XCTAssertTrue(app.buttons["saveMeal"].waitForNonExistence(timeout: 10), "Logged")
        XCTAssertTrue(app.descendants(matching: .any)["loggedSoFar"].exists, "It stays open for the next food")
        app.finishLogging()
    }
}
