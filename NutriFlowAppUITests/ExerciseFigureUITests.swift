import XCTest

/// An exercise in the Library shows its form, moving, above the cues.
final class ExerciseFigureUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testExerciseShowsItsForm() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Form")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.tabBars.buttons["Train"].tap()
        app.scrollTo(app.buttons["exercises"]).tap()
        let squats = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Squats'")).firstMatch
        XCTAssertTrue(app.scrollTo(squats).waitForExistence(timeout: 10))
        squats.tap()
        let figure = app.scrollTo(app.descendants(matching: .any)["exerciseFigure"])
        XCTAssertTrue(figure.waitForExistence(timeout: 5))
        XCTAssertTrue(figure.label.hasPrefix("Drawing of squats"), figure.label)
        attach(app, "Exercise, its form")
    }
}
