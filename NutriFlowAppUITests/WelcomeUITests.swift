import XCTest

/// A new account's first minute: how it works, a goal, the body, how they train, the targets
/// those make, and reminders; then a short tour of Today. Profile and Settings show what was set.
final class WelcomeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testWelcomeGoalAndReminders() throws {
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
        app.type("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Create account"].tap()

        // How it works, on one page.
        XCTAssertTrue(app.staticTexts["Here’s how NutriFlow works."].waitForExistence(timeout: 15))
        app.dismissSavePassword()
        app.buttons["welcomeNext"].tap()

        // A goal, saved to About you.
        XCTAssertTrue(app.staticTexts["What are you training for?"].waitForExistence(timeout: 3))
        app.buttons["Build muscle"].tap()
        app.buttons["welcomeNext"].tap()

        // The body, for the targets.
        XCTAssertTrue(app.staticTexts["About you"].waitForExistence(timeout: 3))
        for _ in 0..<5 { app.buttons["More weight"].firstMatch.tap() }
        attach(app, "Welcome, body")
        app.buttons["welcomeNext"].tap()

        // How they train: four sessions, upper and lower.
        XCTAssertTrue(app.staticTexts["How do you train?"].waitForExistence(timeout: 3))
        app.buttons["More sessions a week"].firstMatch.tap()
        app.buttons["Upper / Lower"].tap()
        app.buttons["welcomeNext"].tap()

        // The targets those make, already filled in.
        XCTAssertTrue(app.staticTexts["Your daily targets"].waitForExistence(timeout: 3))
        attach(app, "Welcome, targets")
        XCTAssertTrue(app.text(containing: "to build muscle").exists, "How they were worked out")
        let calories = app.descendants(matching: .any)["welcomeCalories"]
        XCTAssertFalse(calories.label.contains("2,000") || calories.label.contains("2000"), calories.label)
        app.buttons["welcomeNext"].tap()

        // Reminders: the phone asks once.
        app.buttons["turnOnReminders"].tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        XCTAssertTrue(app.buttons["Reminders are on"].waitForExistence(timeout: 5))
        app.buttons["welcomeNext"].tap()

        // A short tour of Today, a line at a time, then nothing in the way.
        let tour = app.descendants(matching: .any)["tourText"]
        XCTAssertTrue(tour.waitForExistence(timeout: 10))
        XCTAssertTrue(tour.label.contains("how you feel"), tour.label)
        attach(app, "Tour, first stop")
        app.buttons["tourNext"].tap()
        XCTAssertTrue(app.text(containing: "Log your next meal").waitForExistence(timeout: 3))
        app.buttons["tourNext"].tap()
        XCTAssertTrue(app.text(containing: "Your day in three lines").waitForExistence(timeout: 3))
        attach(app, "Tour, last stop")
        app.buttons["tourNext"].tap()
        XCTAssertTrue(tour.waitForNonExistence(timeout: 3))
        app.scrollToTop()
        XCTAssertTrue(app.buttons["fullCheckIn"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["fullCheckIn"].isHittable)

        // What the welcome set up.
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.text(containing: "Build muscle").waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "Upper / Lower").exists, "The split is in Coaching style")
        app.buttons["settings"].tap()
        XCTAssertTrue(app.text(containing: "Check-in, Streak, Sundays").waitForExistence(timeout: 5))
        app.buttons["notifications"].tap()
        XCTAssertEqual(app.switches["reminder-streak"].value as? String, "1")

        // Once is enough: the welcome doesn't come back.
        app.launchArguments = ["-skipIntro"]
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Here’s how NutriFlow works."].waitForExistence(timeout: 2))
        XCTAssertFalse(tour.exists, "Nor the tour")
    }
}
