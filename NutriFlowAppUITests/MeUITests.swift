import XCTest

/// Me: your rhythm, your body and the targets it suggests, inviting a friend, and Settings
/// behind the gear.
final class MeUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testRhythmBodyTargetsAndInvite() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.quickAdd("Overnight oats", calories: "450", protein: "22")
        XCTAssertTrue(app.text(containing: "450 of").waitForExistence(timeout: 10), "Logged, on Today's summary")

        // The day just logged starts the streak.
        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.text(containing: "1 days in a row").waitForExistence(timeout: 5)
                      || app.staticTexts["day in a row"].exists)
        XCTAssertTrue(app.buttons["shareWeek"].waitForExistence(timeout: 10), "The week card is ready to share")

        // The body sheet suggests targets from its defaults (170 cm, 70 kg, born 1995, 5 sessions a week).
        app.scrollTo(app.buttons["personalSetting"]).tap()
        app.buttons["Your body"].tap()
        XCTAssertTrue(app.text(containing: "Suggested targets").waitForExistence(timeout: 5))
        XCTAssertTrue(app.text(containing: "2,350 kcal and 100 g protein").exists)
        app.scrollTo(app.buttons["useSuggestedTargets"]).tap()
        XCTAssertTrue(app.buttons["useSuggestedTargets"].waitForNonExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        app.scrollToTop()
        XCTAssertTrue(app.text(containing: "2,350 kcal, 100 g protein").waitForExistence(timeout: 10), "Fuel targets took them")

        // Inviting shares a link with your code.
        XCTAssertTrue(app.scrollTo(app.buttons["inviteFriend"]).exists)
        XCTAssertTrue(app.text(containing: "Share your link").exists)

        // Settings is behind the gear, and Me no longer lists it.
        XCTAssertFalse(app.buttons["Delete account"].exists)
        app.buttons["settings"].tap()
        XCTAssertTrue(app.scrollTo(app.buttons["Delete account"]).exists)
    }

    /// Last week opens from Profile any day, with its numbers or a plain line when empty.
    @MainActor func testLastWeekFromProfile() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Week")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["weekReviewSetting"]).tap()
        XCTAssertTrue(app.staticTexts["Last week"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.text(containing: "Nothing was logged that week.").exists)
        attach(app, "Last week")
    }
}
