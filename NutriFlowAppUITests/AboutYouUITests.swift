import XCTest

/// Me → Your coach: telling the coach about yourself, and seeing what it remembers.
final class AboutYouUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testAboutYouIsSavedAndMemoryStartsEmpty() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["personalSetting"]).tap()
        app.buttons["About you"].tap()
        app.buttons["Build muscle"].tap()
        app.buttons["Vegetarian"].tap()
        app.type("Left knee", into: app.textFields["aboutInjuries"])
        app.buttons["saveAbout"].tap()
        XCTAssertTrue(app.buttons["saveAbout"].waitForNonExistence(timeout: 10), "Saved and closed")
        XCTAssertTrue(app.text(containing: "Build muscle, vegetarian").waitForExistence(timeout: 5), "The row shows what was saved")

        // Saved to the account: still there after a relaunch, and in the sheet.
        app.launchArguments = ["-skipIntro"]
        app.terminate()
        app.launch()
        app.tabBars.buttons["Profile"].tap()
        app.scrollTo(app.buttons["personalSetting"]).tap()
        app.buttons["About you"].tap()
        XCTAssertTrue(app.buttons["Build muscle"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Build muscle"].isSelected)
        XCTAssertEqual(app.textFields["aboutInjuries"].value as? String, "Left knee")
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["saveAbout"].waitForNonExistence(timeout: 5))

        // How the coach coaches: picked here, read back after saving.
        app.buttons["coachStyleSetting"].tap()
        app.buttons["Straight to the point"].tap()
        app.buttons["Short answers"].tap()
        app.scrollTo(app.buttons["Upper / Lower"]).tap()
        app.buttons["saveCoachStyle"].tap()
        XCTAssertTrue(app.text(containing: "Straight to the point, short answers, Upper / Lower").waitForExistence(timeout: 10))
        attach(app, "Personal")

        app.buttons["What your coach remembers"].tap()
        XCTAssertTrue(app.text(containing: "Nothing yet.").waitForExistence(timeout: 10))
    }
}
