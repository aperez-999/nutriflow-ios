import XCTest

/// Fuel's days and exact targets, and the Profile tab, against a test backend.
final class FuelAndProfileUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testPastDaysAndExactTargets() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Days")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.tabBars.buttons["Fuel"].tap()

        // Yesterday: add a dinner, then log it again today from its menu.
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!
        let yesterdayButton = app.buttons[yesterday.formatted(date: .complete, time: .omitted)]
        // On a Monday, yesterday is in the week before.
        if !yesterdayButton.exists { app.buttons["Week before"].tap() }
        yesterdayButton.tap()
        XCTAssertTrue(app.staticTexts["Yesterday"].waitForExistence(timeout: 5))
        app.buttons["Add to dinner"].tap()
        app.type("Pasta bake\n", into: app.textFields["search"])
        app.buttons["quickAdd"].tap()
        app.type("700", into: app.textFields["calories"])
        app.buttons["saveMeal"].tap()
        app.finishLogging()
        XCTAssertTrue(app.staticTexts["Pasta bake"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "food 700").exists, "The diary summary counts it")

        // A food's actions are a long press away.
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pasta bake'")).firstMatch.press(forDuration: 1)
        app.buttons["Log again today"].tap()
        app.buttons["jumpToToday"].tap()
        XCTAssertTrue(app.staticTexts["Pasta bake"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "remaining").exists)

        // An exact protein target, typed.
        app.buttons["Edit targets"].tap()
        app.buttons["Custom"].tap()
        app.clearAndType("175", into: app.textFields["Protein"])
        XCTAssertFalse(app.staticTexts["lowCalories"].exists)
        // Under 1,200 kcal a day it can still be saved, with a note.
        app.clearAndType("40", into: app.textFields["Carbs"])
        app.clearAndType("20", into: app.textFields["Fat"])
        XCTAssertTrue(app.staticTexts["lowCalories"].waitForExistence(timeout: 5))
        attach(app, "Low targets")
        app.buttons["saveTargets"].tap()
        XCTAssertTrue(app.text(containing: "/ 175 g").waitForExistence(timeout: 10))
    }

    @MainActor func testMeTabAccountAndDeletion() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Me")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["profileDetail"].exists)

        // Rename, in Settings behind the gear; Me shows the new name.
        app.buttons["settings"].tap()
        app.buttons["Name and email"].tap()
        app.clearAndType("\(name) R", into: app.textFields["profileName"])
        app.buttons["saveProfile"].tap()
        XCTAssertTrue(app.buttons["saveProfile"].waitForNonExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["\(name) R"].waitForExistence(timeout: 10))
        app.buttons["settings"].tap()

        // A wrong current password is refused without signing out.
        app.buttons["Password"].tap()
        // Return moves to the next field, and saves from the last one.
        app.type("not-it\n", into: app.secureTextFields["currentPassword"])
        app.typeText("newsecret1\n")
        app.typeText("newsecret1\n")
        XCTAssertTrue(app.staticTexts["Current password is incorrect"].waitForExistence(timeout: 10))
        app.buttons["Close"].firstMatch.tap()

        // Appearance switches at once.
        app.buttons["Dark"].tap()
        XCTAssertTrue(app.buttons["Dark"].isSelected)
        app.buttons["Device"].tap()

        // Deleting the account ends at the welcome screen, and the login is gone.
        app.scrollTo(app.buttons["Delete account"]).tap()
        app.type("blue kayak river", into: app.secureTextFields["deletePassword"])
        app.buttons["confirmDelete"].tap()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 15))
        app.buttons["Log in"].tap()
        app.type(email, into: app.textFields["email"])
        app.type("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.staticTexts["Invalid email or password"].waitForExistence(timeout: 10))
    }
}
