import XCTest

/// Me → Meals: renaming a meal carries what was logged under it, and an added meal becomes a
/// section of Fuel's diary.
final class MealsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testRenameAndAddAMeal() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // Something logged under Snack, from Fuel's diary.
        app.tabBars.buttons["Fuel"].tap()
        app.scrollTo(app.buttons["Add to snack"]).tap()
        app.quickAddInOpenForm("Apple", calories: "95", protein: "0")
        XCTAssertTrue(app.staticTexts["Apple"].waitForExistence(timeout: 10))

        // Rename Snack, and add a fifth meal.
        app.tabBars.buttons["Profile"].tap()
        app.buttons["settings"].tap()
        app.scrollTo(app.buttons["mealsSetting"]).tap()
        app.buttons["addMeal"].tap()
        app.type("Pre-bed", into: app.textFields["mealName-4"])
        app.clearAndType("Afternoon", into: app.textFields["mealName-3"])
        app.buttons["saveMeals"].tap()
        XCTAssertTrue(app.buttons["saveMeals"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "Afternoon, Pre-bed").exists)

        // Fuel shows both, and the apple moved with the rename.
        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.scrollTo(app.buttons["Add to pre-bed"]).exists)
        XCTAssertTrue(app.staticTexts["Afternoon"].exists)
        XCTAssertFalse(app.staticTexts["Snack"].exists)
        XCTAssertTrue(app.staticTexts["Apple"].exists)
    }
}
