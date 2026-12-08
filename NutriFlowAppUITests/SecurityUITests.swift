import XCTest

/// Settings → Account and Security against a test backend (which has email turned off).
final class SecurityUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testPasswordChangeKeepsThisPhoneAndOtherDevicesCanBeSignedOut() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Lock")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Profile"].tap()
        app.buttons["settings"].tap()

        // A new account's email isn't confirmed; the link can be sent again from here.
        XCTAssertTrue(app.text(containing: "not confirmed").waitForExistence(timeout: 5))
        app.buttons["sendConfirmation"].tap()
        XCTAssertTrue(app.staticTexts["Email isn’t set up on this server yet."].waitForExistence(timeout: 10))

        // Passwords need 10 characters, and a well-known one is refused by the server.
        app.buttons["Password"].tap()
        app.type("blue kayak river", into: app.secureTextFields["currentPassword"])
        app.type("short", into: app.secureTextFields["newPassword"])
        app.type("short", into: app.secureTextFields["confirmNewPassword"])
        XCTAssertFalse(app.buttons["savePassword"].isEnabled)
        app.clearAndType("password123", into: app.secureTextFields["newPassword"])
        app.clearAndType("password123", into: app.secureTextFields["confirmNewPassword"])
        app.buttons["savePassword"].tap()
        XCTAssertTrue(app.text(containing: "too easy to guess").waitForExistence(timeout: 10))
        app.clearAndType("green tea at dawn", into: app.secureTextFields["newPassword"])
        app.clearAndType("green tea at dawn", into: app.secureTextFields["confirmNewPassword"])
        app.buttons["savePassword"].tap()
        XCTAssertTrue(app.buttons["signOutOthers"].waitForExistence(timeout: 10))

        // Still signed in here with the new session: the server accepts it.
        app.scrollTo(app.buttons["signOutOthers"]).tap()
        XCTAssertTrue(app.staticTexts["Signed out everywhere else. You’re still signed in here."].waitForExistence(timeout: 10))

        // And the new password is the one that logs in.
        app.signOut()
        app.type("green tea at dawn", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        app.dismissSavePassword()
    }
}
