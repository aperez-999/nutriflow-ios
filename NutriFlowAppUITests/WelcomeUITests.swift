import XCTest

/// A new account's first minute: the welcome pages, picking a goal, turning on reminders, and
/// the tour of Today. Then Settings → Notifications shows what was turned on.
final class WelcomeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testWelcomeGoalRemindersAndTour() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launchArguments.removeAll { $0 == "-skipOnboarding" }
        app.launch()
        app.buttons["Create account"].tap()
        app.type(name, into: app.textFields["name"])
        app.type(email, into: app.textFields["email"])
        app.type("secret12", into: app.secureTextFields["password"])
        app.type("secret12", into: app.secureTextFields["confirmPassword"])
        app.buttons["Create account"].tap()

        // Three pages on how it works.
        XCTAssertTrue(app.staticTexts["Every morning, a verdict."].waitForExistence(timeout: 15))
        app.buttons["welcomeNext"].tap()
        XCTAssertTrue(app.staticTexts["Food that follows the day."].waitForExistence(timeout: 3))
        app.buttons["welcomeNext"].tap()
        XCTAssertTrue(app.staticTexts["Log in seconds."].waitForExistence(timeout: 3))
        app.buttons["welcomeNext"].tap()

        // A goal, saved to About you.
        XCTAssertTrue(app.staticTexts["What are you training for?"].waitForExistence(timeout: 3))
        app.buttons["Build muscle"].tap()
        app.buttons["welcomeNext"].tap()

        // Reminders: the phone asks once.
        app.buttons["turnOnReminders"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        XCTAssertTrue(app.buttons["Reminders are on"].waitForExistence(timeout: 5))
        app.buttons["welcomeNext"].tap()

        // The tour of Today: three stops.
        let card = app.descendants(matching: .any)["tourCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Your next step"].exists)
        app.buttons["tourNext"].tap()
        XCTAssertTrue(app.staticTexts["Why the day is what it is"].waitForExistence(timeout: 3))
        app.buttons["tourNext"].tap()
        XCTAssertTrue(app.staticTexts["Everything else is under +"].waitForExistence(timeout: 3))
        app.buttons["tourNext"].tap()
        // Then a card on each tab.
        XCTAssertTrue(app.staticTexts["Fuel: your food diary"].waitForExistence(timeout: 3))
        app.buttons["Skip"].tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Check in"].isHittable, "Today works once the tour is over")

        // What the welcome set up.
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.text(containing: "Build muscle").waitForExistence(timeout: 10))
        app.buttons["settings"].tap()
        XCTAssertTrue(app.text(containing: "Check-in, Streak, Sundays").waitForExistence(timeout: 5))
        app.buttons["notifications"].tap()
        XCTAssertEqual(app.switches["reminder-streak"].value as? String, "1")

        // Once is enough: the welcome and tour don't come back.
        app.launchArguments = ["-skipIntro"]
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Every morning, a verdict."].waitForExistence(timeout: 2))
        XCTAssertFalse(card.exists)
    }
}
