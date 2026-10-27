import XCTest

/// Drives the real app. The account test needs a backend with a throwaway database:
/// run with `TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 xcodebuild test ...`.
final class AuthFlowUITests: XCTestCase {
    private let testBackend = ProcessInfo.processInfo.environment["NUTRIFLOW_API_URL"]

    /// The app as on a fresh install: no saved session, no remembered account.
    @MainActor private func freshApp() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession"]
        if let testBackend {
            app.launchEnvironment["NUTRIFLOW_API_URL"] = testBackend
        }
        return app
    }

    @MainActor func testFreshInstallOffersBothWaysIn() {
        let app = freshApp()
        app.launch()

        XCTAssertTrue(app.staticTexts["Not another calorie counter."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Create account"].exists)
        XCTAssertTrue(app.buttons["Log in"].exists)

        app.buttons["Create account"].tap()
        XCTAssertTrue(app.staticTexts["Create your account"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Create account"].isEnabled, "Empty form can't be sent")
    }

    @MainActor func testSignUpSignOutAndLogBackIn() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let app = freshApp()
        let suffix = UUID().uuidString.prefix(6).lowercased()
        let name = "Riley \(suffix)"
        let email = "ios-\(suffix)@example.com"
        app.launch()

        // Sign up.
        app.buttons["Create account"].tap()
        type(name, into: app.textFields["name"])
        type(email, into: app.textFields["email"])
        type("secret12", into: app.secureTextFields["password"])
        type("secret13", into: app.secureTextFields["confirmPassword"])
        XCTAssertTrue(app.staticTexts["The passwords don’t match."].waitForExistence(timeout: 2))
        clearAndType("secret12", into: app.secureTextFields["confirmPassword"])
        app.buttons["Create account"].tap()

        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label ENDSWITH %@", ", \(name).")).firstMatch.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Your goals"].exists)

        // Sign out: log in greets the account by name with its email filled in.
        app.buttons["Account"].tap()
        app.buttons["Sign out"].tap()
        XCTAssertTrue(app.staticTexts["Welcome back, \(name)."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["email"].value as? String, email)

        // A wrong password shows the server's message and stays on log in.
        type("wrong-password", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.staticTexts["Invalid email or password"].waitForExistence(timeout: 10))

        clearAndType("secret12", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.staticTexts["Your goals"].waitForExistence(timeout: 10))

        // Relaunching keeps the session (it is in the Keychain).
        app.launchArguments = []
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["Your goals"].waitForExistence(timeout: 5))

        // Someone else can't take the same name; the form says so at the name field.
        app.buttons["Account"].tap()
        app.buttons["Sign out"].tap()
        app.buttons["Create an account"].tap()
        type(name, into: app.textFields["name"])
        type("other-\(email)", into: app.textFields["email"])
        type("secret12", into: app.secureTextFields["password"])
        type("secret12", into: app.secureTextFields["confirmPassword"])
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.staticTexts["That name is taken. Try adding an initial or a nickname."].waitForExistence(timeout: 10))
    }

    @MainActor private func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        dismissStrongPasswordSuggestion(in: field)
        field.typeText(text)
    }

    /// New-password fields bring up iOS's "Use Strong Password?" sheet, as they do for users.
    /// Choose our own password, the way someone typing one would.
    @MainActor private func dismissStrongPasswordSuggestion(in field: XCUIElement) {
        let app = XCUIApplication()
        guard app.staticTexts["Use Strong Password?"].waitForExistence(timeout: 2) else { return }
        app.buttons["Close"].firstMatch.tap()
        field.tap()
    }

    @MainActor private func clearAndType(_ text: String, into field: XCUIElement) {
        field.tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(current.count, 20)))
        field.typeText(text)
    }
}
