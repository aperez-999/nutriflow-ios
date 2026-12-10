import XCTest

/// Walks every main screen and sheet with a theme on and keeps a screenshot of each, to check
/// the background reaches every edge. It looks, it doesn't assert.
final class ScreenTourUITests: XCTestCase {
    @MainActor func testTour() throws {
        guard testBackend != nil else { throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.") }
        let (name, email) = uniqueAccount("Tour")
        let app = XCUIApplication.fresh()
        app.launchArguments += ["-theme", "Ocean"]
        app.launch()
        app.signUp(name: name, email: email)
        func shot(_ title: String) { sleep(1); attach(app, "Tour \(title)") }
        func back() { app.navigationBars.buttons.element(boundBy: 0).tap() }
        func close() {
            let x = app.buttons["Close"]
            if x.waitForExistence(timeout: 2) { x.tap() } else { app.swipeDown(velocity: .fast) }
        }

        shot("Today")
        app.buttons["moreActions"].tap(); app.buttons["Log meal"].tap(); shot("Log meal"); close()
        app.buttons["readinessCard"].tap(); shot("Check-in"); close()

        app.tabBars.buttons["Fuel"].tap(); shot("Fuel")
        app.swipeUp(); shot("Fuel lower")
        app.tabBars.buttons["Coach"].tap(); shot("Coach")
        app.tabBars.buttons["Library"].tap(); shot("Library")
        let exercise = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'exercise-'")).firstMatch
        if exercise.waitForExistence(timeout: 3) { exercise.tap(); shot("Exercise"); back() }

        app.tabBars.buttons["Profile"].tap(); shot("Profile")
        app.scrollTo(app.buttons["patternsSetting"]).tap(); shot("Patterns"); back()
        app.scrollTo(app.buttons["savedMealsSetting"]).tap(); shot("Saved meals"); back()
        app.buttons["settings"].tap(); shot("Settings")
        app.swipeUp(); shot("Settings lower")
    }
}
