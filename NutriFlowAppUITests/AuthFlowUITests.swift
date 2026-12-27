import XCTest

/// Drives the real app. The account test needs a backend with a throwaway database:
/// run with `TEST_RUNNER_NUTRIFLOW_API_URL=http://localhost:3001 xcodebuild test ...`.
final class AuthFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testLaunchIntroGivesWayToTheApp() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession"]
        app.launch()

        let intro = app.descendants(matching: .any)["launchIntro"]
        XCTAssertTrue(intro.waitForNonExistence(timeout: 8), "The intro ends on its own")
        XCTAssertTrue(app.buttons["Create account"].isHittable)

        // Only the first time.
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["Create account"].waitForExistence(timeout: 5))
        XCTAssertFalse(intro.exists, "The intro plays once")
    }

    @MainActor func testTappingSkipsTheLaunchIntro() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession", "-holdIntro"]
        app.launch()

        let intro = app.descendants(matching: .any)["launchIntro"]
        XCTAssertTrue(intro.waitForExistence(timeout: 5), "The intro shows")
        XCTAssertEqual(intro.label, "NutriFlow")
        intro.tap()
        XCTAssertTrue(intro.waitForNonExistence(timeout: 3), "A tap skips it")
        XCTAssertTrue(app.buttons["Create account"].isHittable)
    }

    @MainActor func testFreshInstallOffersBothWaysIn() {
        let app = XCUIApplication.fresh()
        app.launch()

        XCTAssertTrue(app.staticTexts["Your day, logged in a sentence."].waitForExistence(timeout: 5))
        // The demo goes through eating, training and recovering; a tap jumps ahead.
        let caption = app.staticTexts["demoCaption"]
        XCTAssertEqual(caption.label, "Say what you ate.")
        app.buttons["Recover"].tap()
        XCTAssertTrue(app.staticTexts["Pull, 45 min"].waitForExistence(timeout: 5))
        attach(app, "Welcome, demo")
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
        let (name, email) = uniqueAccount("Riley")
        let app = XCUIApplication.fresh()
        app.launch()

        // An unfinished email is caught before anything is sent, and the password counts down
        // to its 10 characters; a well-known one is refused at the password field.
        app.buttons["Create account"].tap()
        app.type(name, into: app.textFields["name"])
        app.type("riley@example", into: app.textFields["email"])
        app.type("blue", into: app.secureTextFields["password"])
        XCTAssertTrue(app.staticTexts["That email doesn’t look complete."].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts["6 more characters"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["legalNote"].exists)
        XCTAssertFalse(app.buttons["Create account"].isEnabled)
        app.clearAndType(email, into: app.textFields["email"])
        app.clearAndType("password123", into: app.secureTextFields["password"])
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.text(containing: "too easy to guess").waitForExistence(timeout: 10))
        app.clearAndType("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.staticTexts["How do you feel?"].waitForExistence(timeout: 15), "Signed up and on Today")
        app.dismissSavePassword()

        // Sign out: log in greets the account by name with its email filled in.
        app.signOut()
        XCTAssertTrue(app.staticTexts["Welcome back, \(name)."].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["email"].value as? String, email)

        // A wrong password shows the server's message and stays on log in.
        app.type("wrong-password", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.staticTexts["Invalid email or password"].waitForExistence(timeout: 10))

        app.clearAndType("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Log in"].tap()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 10))
        app.dismissSavePassword()

        // Relaunching keeps the session (it is in the Keychain).
        app.launchArguments = []
        app.terminate()
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 5))

        // Someone else can't take the same name; the form says so at the name field.
        app.signOut()
        app.buttons["Create an account"].tap()
        app.type(name, into: app.textFields["name"])
        app.type("other-\(email)", into: app.textFields["email"])
        app.type("blue kayak river", into: app.secureTextFields["password"])
        app.buttons["Create account"].tap()
        XCTAssertTrue(app.staticTexts["That name is taken. Try adding an initial or a nickname."].waitForExistence(timeout: 10))
    }
}
