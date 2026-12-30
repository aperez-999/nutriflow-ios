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
    @MainActor func signUp(name: String, email: String, password: String = "blue kayak river") {
        buttons["Create account"].tap()
        type(name, into: textFields["name"])
        type(email, into: textFields["email"])
        type(password, into: secureTextFields["password"])
        buttons["Create account"].tap()
        XCTAssertTrue(tabBars.buttons["Today"].waitForExistence(timeout: 15), "Signed in")
        dismissSavePassword()
    }

    /// iOS offers to save a new password to the keychain once the account is made, as it does
    /// for users; a test says no.
    @MainActor func dismissSavePassword() {
        let notNow = buttons["Not Now"]
        // It can come back once more after the first answer; answer until it stays away.
        var wait: TimeInterval = 4
        while notNow.waitForExistence(timeout: wait) {
            notNow.tap()
            // A tap while the prompt is still leaving would be lost.
            _ = notNow.waitForNonExistence(timeout: 5)
            wait = 2
        }
    }

    /// The phone asks once about notifications; a test says yes.
    @MainActor func allowNotifications() {
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
    }

    @MainActor func type(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        reveal(field)
        field.tap()
        // New-password fields bring up iOS's "Use Strong Password?" sheet, as they do for
        // users; choose our own, the way someone typing one would.
        // On a busy Mac it can come late or miss the first tap, so close it until it's gone.
        let offer = staticTexts["Use Strong Password?"]
        var wait: TimeInterval = field.elementType == .secureTextField ? 3 : 1
        for _ in 0..<3 where offer.waitForExistence(timeout: wait) {
            buttons["Close"].firstMatch.tap()
            _ = offer.waitForNonExistence(timeout: 5)
            field.tap()
            wait = 1
        }
        field.typeText(text)
    }

    /// Scrolls a little at a time until `field` is clear of the keyboard, or of the foot of the
    /// screen where a sheet pins its button, so a tap lands on it and not on what covers it.
    @MainActor func reveal(_ field: XCUIElement) {
        for _ in 0..<6 {
            let keyboard = keyboards.firstMatch
            let floor = (keyboard.exists ? keyboard.frame.minY : frame.maxY) - 110
            guard field.frame.maxY > floor else { return }
            let start = coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)))
        }
    }

    @MainActor func clearAndType(_ text: String, into field: XCUIElement) {
        reveal(field)
        // At the end of the text, so the deletes reach it whichever way the field is aligned.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        let current = (field.value as? String) ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: max(current.count, 20)))
        field.typeText(text)
    }

    /// Signs out from Settings, behind the gear in Profile.
    @MainActor func signOut() {
        tabBars.buttons["Profile"].tap()
        buttons["settings"].tap()
        scrollTo(buttons["Sign out"]).tap()
    }

    /// One of Today's actions: the button if it's showing (the next step, or a toolbar
    /// button elsewhere), otherwise from the + menu.
    @MainActor func todayAction(_ title: String) {
        let button = buttons[title].firstMatch
        if button.exists && button.isHittable {
            button.tap()
            return
        }
        buttons["moreActions"].tap()
        XCTAssertTrue(buttons[title].firstMatch.waitForExistence(timeout: 3), "\(title) is under +")
        buttons[title].firstMatch.tap()
    }

    /// Logs a meal by name and numbers ("Quick add").
    @MainActor func quickAdd(_ name: String, calories: String, protein: String) {
        todayAction("Log meal")
        quickAddInOpenForm(name, calories: calories, protein: protein)
    }

    /// The same, in a meal form that is already open.
    /// `staysOpen` is false where the form closes once it has the food (adding to a saved meal).
    @MainActor func quickAddInOpenForm(_ name: String, calories: String, protein: String, staysOpen: Bool = true) {
        type(name + "\n", into: textFields["search"])
        buttons["quickAdd"].tap()
        type(calories, into: textFields["calories"])
        type(protein, into: textFields["protein"])
        buttons["saveMeal"].tap()
        if staysOpen { finishLogging() }
    }

    /// After logging, the meal sheet stays open for the next food: wait for the save, then Done.
    func finishLogging(file: StaticString = #filePath, line: UInt = #line) {
        let done = buttons["doneLogging"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "Logged", file: file, line: line)
        done.tap()
    }

    /// Back to the top of a scrolled screen.
    /// Writes lines on the open workout notebook, after what's there.
    @MainActor func writeNotebook(_ text: String) {
        let page = textViews["notebook"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        page.tap()
        if let value = page.value as? String, !value.isEmpty {
            // Put the cursor at the end of a page that already has lines.
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.95)).tap()
        }
        page.typeText(text)
    }

    @MainActor func scrollToTop() {
        for _ in 0..<4 { swipeDown() }
    }

    /// Scrolls down until `element` can be tapped, a few swipes at most.
    @MainActor @discardableResult func scrollTo(_ element: XCUIElement) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<6 where !element.isHittable {
            // The offer to save a new password can come late, over whatever is on screen.
            if buttons["Not Now"].exists { dismissSavePassword() } else { swipeUp() }
        }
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

extension XCTestCase {
    /// A screenshot kept with the results, to look at the screen after a run.
    @MainActor func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }
}
