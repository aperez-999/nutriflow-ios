import XCTest

/// Fuel's diary: a meal's totals in its header, a food fixed after logging, moved to another
/// meal, and several chosen at once with Select.
final class FuelEditingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testEditMoveAndSelectFoods() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.quickAdd("Chiken wrap", calories: "450", protein: "30")
        XCTAssertTrue(app.staticTexts["Chiken wrap"].waitForExistence(timeout: 10))
        app.quickAdd("Apple", calories: "95", protein: "0")
        XCTAssertTrue(app.staticTexts["Apple"].waitForExistence(timeout: 10))

        // The meal's header adds them up; the foods show only their calories.
        app.tabBars.buttons["Fuel"].tap()
        let totals = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'mealTotals-'")).firstMatch
        XCTAssertTrue(app.scrollTo(totals).waitForExistence(timeout: 10))
        XCTAssertTrue(totals.label.replacingOccurrences(of: "\u{00A0}", with: " ").hasPrefix("P 30 g"), totals.label)
        attach(app, "Fuel diary")

        // A tap on a food fixes it: the name, and "I had two".
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chiken wrap'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Edit food"].waitForExistence(timeout: 5))
        app.clearAndType("Chicken wrap", into: app.textFields["editFoodName"])
        app.buttons["2×"].tap()
        XCTAssertEqual(app.textFields["calories"].value as? String, "900")
        attach(app, "Edit food")
        app.buttons["saveEditedFood"].tap()
        XCTAssertTrue(app.text(containing: "Chicken wrap").waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "900 kcal").exists)

        // Move it to breakfast from its menu.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken wrap'")).firstMatch.press(forDuration: 1)
        app.buttons["Move to"].tap()
        // The menu's Breakfast, not the diary's header of the same name.
        let choice = app.collectionViews.buttons["Breakfast"]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertTrue(app.staticTexts["mealTotals-Breakfast"].waitForExistence(timeout: 10), "Breakfast has it now")

        // Select both and delete them together.
        app.scrollToTop()
        app.buttons["selectFoods"].tap()
        app.scrollTo(app.buttons["select-Chicken wrap"]).tap()
        app.scrollTo(app.buttons["select-Apple"]).tap()
        attach(app, "Fuel select")
        app.buttons["deleteSelected"].tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Apple"].waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Chicken wrap"].exists)
    }
}
