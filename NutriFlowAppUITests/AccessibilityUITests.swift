import XCTest

/// The main screens at the largest text size, checked the way VoiceOver and Dynamic Type need:
/// everything has a name, and no text is cut off.
final class AccessibilityUITests: XCTestCase {
    @MainActor func testMainScreensAtTheLargestText() throws {
        guard testBackend != nil else { throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.") }
        let (name, email) = uniqueAccount("Large")
        let app = XCUIApplication.fresh()
        app.launch()
        app.signUp(name: name, email: email)
        app.quickAdd("Chicken and rice bowl", calories: "620", protein: "45")
        app.terminate()
        app.launchArguments = ["-skipIntro", "-skipOnboarding", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["Today"].waitForExistence(timeout: 15))

        var found: [String] = []
        func check(_ screen: String) throws {
            sleep(1)
            attach(app, "Large \(screen)")
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .textClipped, .hitRegion, .trait]) { issue in
                let element = issue.element
                found.append("\(screen): \(issue.compactDescription) [\(element?.identifier ?? "")|\(element?.label.prefix(70) ?? "")|\(element.map { "\($0.frame)" } ?? "")]")
                return true
            }
        }
        func lower() { app.swipeUp() }

        try check("Today"); lower(); try check("Today lower"); lower(); try check("Today end")
        for tab in ["Fuel", "Coach", "Train", "Profile"] {
            app.tabBars.buttons[tab].tap()
            try check(tab); lower(); try check("\(tab) lower")
        }
        app.scrollToTop()
        app.buttons["settings"].tap()
        try check("Settings"); lower(); try check("Settings lower")

        app.tabBars.buttons["Today"].tap()
        app.scrollToTop()
        app.todayAction("Log meal")
        try check("Log meal")
        app.buttons["Close"].firstMatch.tap()

        app.tabBars.buttons["Train"].tap()
        app.scrollToTop()
        app.scrollTo(app.buttons["writeWorkout"]).tap()
        app.writeNotebook("Push\nBench 135 x 8, 8, 6")
        app.buttons["startRest"].tap()
        app.allowNotifications()
        try check("Notebook")
        app.buttons["Close"].firstMatch.tap()
        app.scrollTo(app.buttons["startWorkout"]).tap()
        app.scrollTo(app.buttons["start-Push"]).tap()
        XCTAssertTrue(app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Weight, set 1 of'")).firstMatch.waitForExistence(timeout: 10))
        try check("Live workout")

        XCTAssertTrue(found.isEmpty, found.joined(separator: "\n"))
    }
}
