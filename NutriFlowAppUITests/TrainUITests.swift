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

        let page = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", exercise)).firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10), "The session shows in the notebook")

        // Next time, push brings back what was done.
        app.scrollToTop()
        app.buttons["startWorkout"].tap()
        app.buttons["start-Push"].tap()
        XCTAssertTrue(app.text(containing: "Last time 100").waitForExistence(timeout: 10))
        attach(app, "Next push day")
        app.buttons["discardWorkout"].tap()
        XCTAssertTrue(app.buttons["startWorkout"].waitForExistence(timeout: 5))
    }

    /// Written like a notebook: each line read as it's typed, saved as exercises, and the next
    /// page can start from it, marking a lift that beats every session before.
    @MainActor func testANotebookPage() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Notes")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Train"].tap()
        app.buttons["writeWorkout"].tap()
        app.writeNotebook("Push\nBench 135 x 8, 8, 6\nDips bw x 12, 10")
        XCTAssertTrue(app.staticTexts["Push"].waitForExistence(timeout: 5), "The first line names it")
        XCTAssertTrue(app.text(containing: "bw x 12, 10").exists, "Each line is read as it's typed")
        XCTAssertTrue(app.text(containing: "min, about").exists)
        attach(app, "Notebook")
        app.buttons["saveNotebook"].tap()
        XCTAssertTrue(app.buttons["saveNotebook"].waitForNonExistence(timeout: 10))

        let saved = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Push' AND label CONTAINS 'Dips'")).firstMatch
        XCTAssertTrue(app.scrollTo(saved).exists, "Saved as a notebook page")
        attach(app, "Train")

        // The next page starts from it, and a heavier bench is marked.
        app.scrollToTop()
        app.buttons["writeWorkout"].tap()
        app.buttons["again-Push"].tap()
        XCTAssertTrue((app.textViews["notebook"].value as? String ?? "").contains("135 x 8, 8, 6"))
        app.writeNotebook("\nBench 145 x 5")
        XCTAssertTrue(app.text(containing: "Best yet").waitForExistence(timeout: 5))
        attach(app, "Next page")
    }
}
