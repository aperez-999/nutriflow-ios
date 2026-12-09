import XCTest

/// Saved meals: made from a meal in the diary, a food added, logged from Today's +, found in the
/// meal form's Saved, and deleted from Profile.
final class SavedMealsUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testSaveAMealLogItInOneTapAndDeleteIt() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.quickAdd("Overnight oats", calories: "420", protein: "24")
        XCTAssertTrue(app.text(containing: "420 of").waitForExistence(timeout: 10), "Logged, on Today's summary")

        // Fuel: save that meal, and add a banana to it.
        app.tabBars.buttons["Fuel"].tap()
        let mealMenu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mealMenu-'")).firstMatch
        app.scrollTo(mealMenu).tap()
        app.buttons["Save as a meal"].tap()
        XCTAssertTrue(app.staticTexts["New saved meal"].waitForExistence(timeout: 5))
        app.clearAndType("Usual breakfast", into: app.textFields["savedMealName"])
        app.buttons["addFoodToSaved"].tap()
        XCTAssertTrue(app.staticTexts["Add a food"].waitForExistence(timeout: 5))
        app.quickAddInOpenForm("Banana", calories: "105", protein: "1", staysOpen: false)
        XCTAssertTrue(app.staticTexts["Banana"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Overnight oats"].exists)
        attach(app, "Saved meal")
        app.buttons["saveSavedMeal"].tap()
        XCTAssertTrue(app.buttons["saveSavedMeal"].waitForNonExistence(timeout: 10))

        // Today's + logs it in one tap.
        app.tabBars.buttons["Today"].tap()
        app.buttons["moreActions"].tap()
        app.buttons["Saved meals"].tap()
        let item = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Usual breakfast'")).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        XCTAssertTrue(item.label.contains("525 kcal"))
        item.tap()
        XCTAssertTrue(app.text(containing: "945 of").waitForExistence(timeout: 10), "Logged in one tap")

        // The meal form lists it under Saved.
        app.todayAction("Log meal")
        XCTAssertTrue(app.buttons["mealPhoto"].waitForExistence(timeout: 5))
        attach(app, "Log a meal")
        app.buttons["Saved"].tap()
        XCTAssertTrue(app.buttons["Log Usual breakfast"].waitForExistence(timeout: 5))
        attach(app, "Log a meal, saved")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Usual breakfast'")).firstMatch.tap()
        XCTAssertTrue(app.text(containing: "Saved meal, 2 foods").waitForExistence(timeout: 5))
        attach(app, "Saved meal chosen")
        app.swipeDown(velocity: .fast)

        // Profile: change it, then delete it.
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["savedMealsSetting"]).tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Usual breakfast'")).firstMatch.tap()
        // To the very end, so the button pinned at the bottom isn't over it.
        app.scrollTo(app.buttons["deleteSavedMeal"])
        app.swipeUp()
        app.buttons["deleteSavedMeal"].tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.text(containing: "None yet").waitForExistence(timeout: 10))
    }

}
