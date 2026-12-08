import XCTest

/// Barcode to log, against a test backend (which asks Open Food Facts, so this needs the
/// internet). The Simulator has no camera, so the app offers to type the number instead.
final class ScanFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor func testScanCheckTheFitAndLogAgain() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Jo")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)

        // Pringles Original, a US UPC.
        app.todayAction("Scan a barcode")
        XCTAssertTrue(app.staticTexts["Type the barcode"].waitForExistence(timeout: 5))
        app.type("038000138416", into: app.textFields["barcodeNumber"])
        app.buttons["lookUpBarcode"].tap()

        XCTAssertTrue(app.staticTexts["Original Potato Crisps"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Fits today."].exists)
        XCTAssertTrue(app.text(containing: "Leaves").exists)

        app.buttons["More"].tap()
        XCTAssertTrue(app.buttons["Log 1.5 servings"].waitForExistence(timeout: 2))
        app.buttons["logScanned"].tap()
        XCTAssertTrue(app.staticTexts["Pringles Original Potato Crisps"].waitForExistence(timeout: 10))

        // It is now a usual food: one tap logs it again.
        app.todayAction("Log meal")
        XCTAssertTrue(app.descendants(matching: .any)["foodHistory"].waitForExistence(timeout: 5))
        app.buttons["Log Pringles Original Potato Crisps again"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["loggedSoFar"].waitForExistence(timeout: 10))
        app.finishLogging()
        XCTAssertTrue(app.staticTexts["Pringles Original Potato Crisps"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts.matching(identifier: "Pringles Original Potato Crisps").count, 2)

        // An unknown barcode leads to the meal form.
        app.todayAction("Scan a barcode")
        app.type("00000000", into: app.textFields["barcodeNumber"])
        app.buttons["lookUpBarcode"].tap()
        XCTAssertTrue(app.staticTexts["No match"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["chooseLabelPhoto"].exists, "A photo of the label can add it")
        app.buttons["typeInstead"].tap()
        XCTAssertTrue(app.staticTexts["Log a meal"].waitForExistence(timeout: 5))
    }
}
