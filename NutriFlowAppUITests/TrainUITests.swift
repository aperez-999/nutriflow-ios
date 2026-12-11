import XCTest

/// A push day logged live on Train: named in one tap, a set ticked off with the rest timer
/// running, finished with the calories and where they came from, then saved to the history.
/// The next push day brings it back with last time's numbers.
final class TrainUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testAPushDaySetBySet() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Lifter")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Train"].tap()
        app.buttons["startWorkout"].tap()
        let push = app.buttons["start-Push"]
        XCTAssertTrue(push.waitForExistence(timeout: 10))
        push.tap()

        // A first push day starts with a few exercises; fill in and tick off the first set.
        let weight = app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Weight, set 1 of'")).firstMatch
        XCTAssertTrue(weight.waitForExistence(timeout: 10))
        let exercise = String(weight.label.dropFirst("Weight, set 1 of ".count))
        weight.tap()
        weight.typeText("100")
        let reps = app.textFields["Reps, set 1 of \(exercise)"]
        reps.tap()
        reps.typeText("8")
        app.buttons["Done"].firstMatch.tap()
        app.buttons["done-\(exercise)-1"].tap()
        XCTAssertTrue(app.buttons["restTimer"].waitForExistence(timeout: 3), "the rest starts")
        attach(app, "Live session")

        app.buttons["finishWorkout"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["workoutCalories"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.text(containing: "Estimated from").exists, "says where the number came from")
        attach(app, "Review")
        app.buttons["saveWorkout"].tap()

        XCTAssertTrue(app.text(containing: "1 exercise,").waitForExistence(timeout: 10))

        // Next time, push brings back what was done.
        app.scrollToTop()
        app.buttons["startWorkout"].tap()
        app.buttons["start-Push"].tap()
        XCTAssertTrue(app.text(containing: "Last time 100").waitForExistence(timeout: 10))
        attach(app, "Next push day")
        app.buttons["discardWorkout"].tap()
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 5))
    }

    /// The quick form on Today can switch to logging each exercise and set.
    @MainActor func testTodaySwitchesToSetBySet() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Switch")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.todayAction("Log workout")
        app.scrollTo(app.buttons["logSetBySet"]).tap()
        XCTAssertTrue(app.descendants(matching: .any)["workoutMinutes"].waitForExistence(timeout: 10), "opens the after-the-fact session")
    }
}
