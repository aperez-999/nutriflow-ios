import XCTest

/// Settings → Preferences: text size, appearance, the day weeks start on and haptics, each
/// kept on this phone. Screenshots of the main screens are attached to the result.
final class PreferencesUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testPreferencesChangeTheApp() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Rae")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.buttons["fullCheckIn"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["planSession"].waitForExistence(timeout: 5))
        attach(app, "Check-in")
        app.buttons["saveCheckIn"].tap()
        XCTAssertTrue(app.text(containing: "Checked in").waitForExistence(timeout: 10))
        app.quickAdd("Greek yogurt bowl", calories: "380", protein: "28")
        XCTAssertTrue(app.text(containing: "380 of").waitForExistence(timeout: 10), "Logged, on Today's summary")
        attach(app, "Today")
        app.buttons["plan-Fuel"].tap()
        attach(app, "Today, Fuel open")
        app.swipeUp()
        attach(app, "Today, scrolled")
        app.tabBars.buttons["Fuel"].tap()
        attach(app, "Fuel")
        app.tabBars.buttons["Coach"].tap()
        attach(app, "Coach")
        app.tabBars.buttons["Library"].tap()
        attach(app, "Library")
        app.tabBars.buttons["Profile"].tap()
        attach(app, "Profile")

        // Preferences sit together in Settings, at their defaults.
        app.buttons["settings"].tap()
        XCTAssertTrue(app.text(containing: "Preferences").waitForExistence(timeout: 5))
        attach(app, "Settings")
        app.swipeUp()
        attach(app, "Settings, appearance")
        // The privacy policy opens in the app, written for the phone.
        app.scrollTo(app.buttons["open-privacy"]).tap()
        XCTAssertTrue(app.text(containing: "Apple Health").waitForExistence(timeout: 5))
        attach(app, "Privacy policy")
        app.navigationBars.buttons.firstMatch.tap()
        app.scrollToTop()
        XCTAssertTrue(app.scrollTo(app.buttons["Default"]).isSelected)
        XCTAssertTrue(app.buttons["Monday"].isSelected)

        app.buttons["Smaller"].tap()
        XCTAssertTrue(app.buttons["Smaller"].isSelected)
        app.scrollTo(app.buttons["Sunday"]).tap()
        XCTAssertTrue(app.buttons["Sunday"].isSelected)
        let haptics = app.scrollTo(app.switches["hapticsToggle"])
        XCTAssertEqual(haptics.value as? String, "1", "Haptics start on")
        haptics.switches.firstMatch.tap()
        XCTAssertEqual(app.switches["hapticsToggle"].value as? String, "0")
        attach(app, "Settings, changed")

        // The smaller text reaches every tab; dark appearance too.
        app.scrollToTop()
        app.buttons["Dark"].tap()
        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.text(containing: "380 of").waitForExistence(timeout: 5))
        attach(app, "Today, smaller text, dark")

        // They stay after a relaunch (the session does too).
        app.terminate()
        let again = XCUIApplication()
        again.launchArguments = ["-skipIntro", "-skipOnboarding"]
        again.launchEnvironment = app.launchEnvironment
        again.launch()
        again.tabBars.buttons["Profile"].tap()
        again.buttons["settings"].tap()
        XCTAssertTrue(again.scrollTo(again.buttons["Smaller"]).isSelected)
        XCTAssertTrue(again.buttons["Sunday"].isSelected)
    }

}
