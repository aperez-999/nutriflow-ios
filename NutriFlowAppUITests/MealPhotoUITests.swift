import XCTest

/// The ways into a meal photo estimate: the meal form's Photo, and the scanner's Meal photo.
/// The estimate itself needs a real photo and the server's image model, so it is checked on a
/// phone.
final class MealPhotoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testPhotoFromTheMealFormAndFromTheScanner() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Pic")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // From the meal form.
        app.todayAction("Log meal")
        app.buttons["mealPhoto"].tap()
        XCTAssertTrue(app.staticTexts["Photo of your meal"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["choosePhoto"].exists)
        XCTAssertFalse(app.buttons["estimateMeal"].isEnabled, "Nothing to estimate without a photo")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["mealPhoto"].waitForExistence(timeout: 5), "Back on the meal form")
        app.swipeDown(velocity: .fast)

        // From the scanner, which hands over to the same estimate.
        XCTAssertTrue(app.buttons["moreActions"].waitForExistence(timeout: 5))
        app.todayAction("Scan a barcode")
        XCTAssertTrue(app.staticTexts["Type the barcode"].waitForExistence(timeout: 5))
        app.buttons["scanMealPhoto"].tap()
        XCTAssertTrue(app.staticTexts["Photo of your meal"].waitForExistence(timeout: 5))
    }
}
