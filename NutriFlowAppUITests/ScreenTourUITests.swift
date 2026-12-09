import XCTest

/// Not a check: a screenshot of every main screen with a realistic day logged, in light and
/// dark, for design reviews. Run it alone and read its attachments.
final class ScreenTourUITests: XCTestCase {
    @MainActor func testScreenTour() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Maya")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        XCTAssertTrue(app.buttons["Check in"].waitForExistence(timeout: 10))
        attach(app, "Today, empty")

        // A morning: checked in, two meals logged.
        app.buttons["Check in"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSession"].waitForExistence(timeout: 5))
        attach(app, "Check-in")
        app.buttons["sore-legs"].tap()
        app.buttons["45 min"].tap()
        app.buttons["saveCheckIn"].tap()
        app.quickAdd("Greek yogurt with berries", calories: "320", protein: "24")
        app.quickAdd("Chicken rice bowl", calories: "640", protein: "48")
        XCTAssertTrue(app.text(containing: "960 of").waitForExistence(timeout: 10))

        tour(app, "light")

        // The same screens in dark.
        app.terminate()
        app.launchArguments = ["-skipIntro", "-appearance", "Dark"]
        app.launch()
        XCTAssertTrue(app.text(containing: "960 of").waitForExistence(timeout: 15))
        tour(app, "dark")
    }

    @MainActor private func tour(_ app: XCUIApplication, _ mode: String) {
        _ = app.descendants(matching: .any)["toast"].waitForNonExistence(timeout: 6)
        attach(app, "Today, \(mode)")
        app.swipeUp()
        attach(app, "Today lower, \(mode)")
        app.scrollToTop()

        app.buttons["moreActions"].tap()
        attach(app, "Today + menu, \(mode)")
        app.buttons["Log meal"].tap()
        XCTAssertTrue(app.staticTexts["Log a meal"].waitForExistence(timeout: 5))
        attach(app, "Log a meal, \(mode)")
        app.swipeDown(velocity: .fast)

        app.tabBars.buttons["Fuel"].tap()
        XCTAssertTrue(app.buttons["openCalendar"].waitForExistence(timeout: 5))
        attach(app, "Fuel, \(mode)")
        app.swipeUp()
        attach(app, "Fuel lower, \(mode)")

        app.tabBars.buttons["Coach"].tap()
        attach(app, "Coach, \(mode)")
        app.tabBars.buttons["Library"].tap()
        attach(app, "Library, \(mode)")
        app.tabBars.buttons["Profile"].tap()
        attach(app, "Profile, \(mode)")
        app.buttons["settings"].tap()
        XCTAssertTrue(app.text(containing: "Preferences").waitForExistence(timeout: 5))
        attach(app, "Settings, \(mode)")
        app.swipeUp()
        attach(app, "Settings lower, \(mode)")
        app.navigationBars.buttons.firstMatch.tap()
        app.tabBars.buttons["Today"].tap()
    }
}
