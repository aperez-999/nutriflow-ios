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
        XCTAssertTrue(app.text(containing: "450 of").waitForExistence(timeout: 10), "Logged, on Today's summary")
        app.quickAdd("Apple", calories: "95", protein: "0")
        XCTAssertTrue(app.text(containing: "545 of").waitForExistence(timeout: 10), "Logged, on Today's summary")

        // The meal's header adds them up; the foods show only their calories.
        app.tabBars.buttons["Fuel"].tap()
        let totals = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'mealTotals-'")).firstMatch
        XCTAssertTrue(app.scrollTo(totals).waitForExistence(timeout: 10))
        XCTAssertTrue(totals.label.hasPrefix("Protein 30 grams"), totals.label)
        attach(app, "Fuel diary")

        // A tap on a food fixes it: the name, and "I had two" (servings, since a quick add has no weight).
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chiken wrap'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Edit food"].waitForExistence(timeout: 5))
        let numbers = app.descendants(matching: .any)["editFoodNumbers"]
        app.buttons["renameFood"].tap()
        app.clearAndType("Chicken wrap", into: app.textFields["editFoodName"])
        // No amount was entered, so it asks; "2 servings" doubles it.
        app.buttons["loggedWeightUnit"].tap()
        app.buttons["servings"].tap()
        app.type("2", into: app.textFields["loggedWeight"])
        app.buttons["useLoggedWeight"].tap()
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "2")
        XCTAssertTrue(numbers.label.contains("900"), numbers.label)
        attach(app, "Edit food")
        app.buttons["saveEditedFood"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["toast"].waitForExistence(timeout: 5), "A toast says it saved")
        XCTAssertTrue(app.text(containing: "Chicken wrap").waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "900 kcal").exists)
        XCTAssertTrue(app.staticTexts["2 servings"].exists, "The diary says how much")

        // Servings now, and no weight yet: give it one, then half that weight halves the numbers.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken wrap'")).firstMatch.tap()
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "2")
        app.buttons["addFoodWeight"].tap()
        app.type("10", into: app.textFields["loggedWeight"])
        app.buttons["useLoggedWeight"].tap()
        XCTAssertEqual(app.textFields["portionAmount"].value as? String, "10")
        app.clearAndType("5", into: app.textFields["portionAmount"])
        XCTAssertTrue(numbers.label.contains("450"), numbers.label)
        attach(app, "Edit food by weight")
        app.buttons["saveEditedFood"].tap()
        XCTAssertTrue(app.text(containing: "450 kcal").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["foodAmount"].waitForExistence(timeout: 5), "The diary shows how much it was")

        // Move it to another meal from its menu. In the morning it was logged as breakfast already.
        let other = app.descendants(matching: .any)["mealTotals-Breakfast"].exists ? "Lunch" : "Breakfast"
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken wrap'")).firstMatch.press(forDuration: 1)
        app.buttons["Move to"].tap()
        // The menu's meal, not the diary's header of the same name.
        let choice = app.collectionViews.buttons[other]
        XCTAssertTrue(choice.waitForExistence(timeout: 5))
        choice.tap()
        XCTAssertTrue(app.descendants(matching: .any)["mealTotals-\(other)"].waitForExistence(timeout: 10), "\(other) has it now")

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
