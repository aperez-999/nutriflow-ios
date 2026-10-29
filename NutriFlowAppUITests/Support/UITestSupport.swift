import XCTest

/// A test backend on a throwaway database, from `TEST_RUNNER_NUTRIFLOW_API_URL`. Tests that
/// create accounts skip themselves without one.
let testBackend = ProcessInfo.processInfo.environment["NUTRIFLOW_API_URL"]

extension XCUIApplication {
    /// The app as on a fresh install (no saved session, no remembered account), on the test backend.
    @MainActor static func fresh() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetSession", "-skipIntro", "-skipOnboarding"]
        if let testBackend {
            app.launchEnvironment["NUTRIFLOW_API_URL"] = testBackend
        }
        return app
    }

    /// Creates an account from the welcome screen and waits for Today.
    @MainActor func signUp(name: String, email: String, password: String = "secret12") {
        buttons["Create account"].tap()
        type(name, into: textFields["name"])
        type(email, into: textFields["email"])
        type(password, into: secureTextFields["password"])
        type(password, into: secureTextFields["confirmPassword"])
        buttons["Create account"].tap()
        XCTAssertTrue(tabBars.buttons["Today"].waitForExistence(timeout: 15), "Signed in")
    }

    @MainActor func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        // New-password fields bring up iOS's "Use Strong Password?" sheet, as they do for
        // users; choose our own, the way someone typing one would.
        if staticTexts["Use Strong Password?"].waitForExistence(timeout: 1) {
            buttons["Close"].firstMatch.tap()
            field.tap()
        }
        field.typeText(text)
    }

    @MainActor func clearAndType(_ text: String, into field: XCUIElement) {
        // At the end of the text, so the deletes reach it whichever way the field is aligned.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(current.count, 20)))
        field.typeText(text)
    }

    /// Signs out from Settings, behind the gear in Me.
    @MainActor func signOut() {
        tabBars.buttons["Me"].tap()
        buttons["settings"].tap()
        scrollTo(buttons["Sign out"]).tap()
    }

    /// Logs a meal by name and numbers ("Quick add").
    @MainActor func quickAdd(_ name: String, calories: String, protein: String) {
        buttons["Log meal"].firstMatch.tap()
        quickAddInOpenForm(name, calories: calories, protein: protein)
    }

    /// The same, in a meal form that is already open.
    @MainActor func quickAddInOpenForm(_ name: String, calories: String, protein: String) {
        type(name + "\n", into: textFields["search"])
        buttons["quickAdd"].tap()
        type(calories, into: textFields["calories"])
        type(protein, into: textFields["protein"])
        buttons["saveMeal"].tap()
    }

    /// Back to the top of a scrolled screen.
    @MainActor func scrollToTop() {
        for _ in 0..<4 { swipeDown() }
    }

    /// Scrolls down until `element` can be tapped, a few swipes at most.
    @MainActor @discardableResult func scrollTo(_ element: XCUIElement) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<6 where !element.isHittable { swipeUp() }
        return element
    }

    /// Any text containing `fragment`, for labels that combine several values.
    @MainActor func text(containing fragment: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", fragment)).firstMatch
    }
}

/// A name and email no other test run has used.
func uniqueAccount(_ name: String) -> (name: String, email: String) {
    let suffix = UUID().uuidString.prefix(6).lowercased()
    return ("\(name) \(suffix)", "ios-\(suffix)@example.com")
}
