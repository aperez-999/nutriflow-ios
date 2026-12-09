import XCTest

/// Raw against cooked: chicken weighed cooked against its raw entry. And a batch: the pot's
/// foods raw, its cooked weight, and a share logged by weight.
final class CookingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testWeighedCookedAndABatch() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Cook")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // Raw chicken, weighed cooked: the amount turns into raw before it's logged.
        app.todayAction("Log meal")
        app.type("chicken breast", into: app.textFields["search"])
        let raw = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chicken, breast, boneless, skinless, raw'")).firstMatch
        XCTAssertTrue(raw.waitForExistence(timeout: 15))
        raw.tap()
        let note = app.scrollTo(app.staticTexts["weighedNote"])
        XCTAssertTrue(note.label.hasPrefix("These numbers are for it raw"), note.label)
        app.buttons["Cooked"].tap()
        XCTAssertTrue(app.staticTexts["weighedNote"].label.contains("raw, and that’s what gets logged"), app.staticTexts["weighedNote"].label)
        XCTAssertTrue(app.buttons["saveMeal"].label.hasSuffix("cooked"), app.buttons["saveMeal"].label)
        attach(app, "Weighed cooked")
        app.buttons["saveMeal"].tap()
        app.finishLogging()

        // A batch: the pot's food raw, then what it all weighed cooked.
        app.quickAdd("Ground beef, raw", calories: "2540", protein: "172")
        app.tabBars.buttons["Fuel"].tap()
        let mealMenu = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'mealMenu-'")).firstMatch
        app.scrollTo(mealMenu).tap()
        app.buttons["Save as a meal"].tap()
        app.clearAndType("Chili", into: app.textFields["savedMealName"])
        app.scrollTo(app.switches["batchToggle"]).switches.firstMatch.tap()
        app.type("3000", into: app.scrollTo(app.textFields["batchCookedGrams"]))
        // The chicken from before is in the same meal, so the pot is both.
        XCTAssertTrue(app.staticTexts["batchLine"].label.hasPrefix("100 g cooked is 9"), app.staticTexts["batchLine"].label)
        attach(app, "Batch")
        app.buttons["saveSavedMeal"].tap()
        XCTAssertTrue(app.buttons["saveSavedMeal"].waitForNonExistence(timeout: 10))

        // Today's + opens it to weigh a share, never logs the whole pot.
        app.tabBars.buttons["Today"].tap()
        app.buttons["moreActions"].tap()
        app.buttons["Saved meals"].tap()
        app.buttons["Chili, batch"].tap()
        XCTAssertTrue(app.staticTexts["batchNote"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["saveMeal"].label, "Log 750 g")
        attach(app, "A share of the batch")
        app.buttons["saveMeal"].tap()
        let soFar = app.descendants(matching: .any)["loggedSoFar"]
        XCTAssertTrue(soFar.waitForExistence(timeout: 10))
        XCTAssertTrue(soFar.label.contains("Chili"), soFar.label)
        app.finishLogging()
    }
}
