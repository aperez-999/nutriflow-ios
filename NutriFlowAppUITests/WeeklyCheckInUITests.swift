import XCTest

/// Fuel's newer parts: logging a weight for the weekly check-in, and the same breakfast as
/// yesterday in one tap.
final class WeeklyCheckInUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// 154.7 lb stays 154.7 on Fuel, in the list, in the stats and on Profile.
    @MainActor func testWeightKeepsItsDecimal() async throws {
        guard let testBackend else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launchArguments += ["-units", "US"]
        app.launch()
        app.signUp(name: name, email: email)

        app.tabBars.buttons["Profile"].tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Your body'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["saveBody"].waitForExistence(timeout: 5))
        app.buttons["saveBody"].tap()
        XCTAssertTrue(app.text(containing: "154 lb").waitForExistence(timeout: 10))

        // A week of earlier weigh-ins, for the graph.
        try await weighIn(pounds: [156.4, 156.1, 155.8, 156, 155.3, 155.1], email: email, at: testBackend)
        app.terminate()
        app.launchArguments = ["-skipIntro", "-skipOnboarding", "-units", "US"]
        app.launch()
        XCTAssertTrue(app.buttons["fullCheckIn"].waitForExistence(timeout: 20))

        app.tabBars.buttons["Fuel"].tap()
        app.scrollTo(app.buttons["logWeight"]).tap()
        app.type("154.7", into: app.textFields["weightField"])
        app.buttons["saveWeight"].tap()
        XCTAssertTrue(app.text(containing: "154.7 lb").waitForExistence(timeout: 10), "The card")
        app.buttons["weightTimeline"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'weighIn-' AND label CONTAINS '154.7 lb'"))
            .firstMatch.waitForExistence(timeout: 5), "The list")
        XCTAssertTrue(app.text(containing: "−1.7 lb").exists, "The change adds up")
        attach(app, "Weight timeline")
        // A finger on the graph reads a day.
        let graph = app.descendants(matching: .any)["weightChart"].firstMatch
        graph.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 1, thenDragTo: graph.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.5)),
                   withVelocity: .slow, thenHoldForDuration: 1)
        attach(app, "Weight timeline, after a touch")

        app.tabBars.buttons["Profile"].tap()
        XCTAssertTrue(app.text(containing: "154.7 lb").waitForExistence(timeout: 10), "Profile follows")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Your body'")).firstMatch.tap()
        XCTAssertTrue(app.textFields["Weight"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Weight"].value as? String, "154.7", "Opening the sheet doesn't round it")
        attach(app, "Your body")
    }

    /// Saves a weight for each of the days up to yesterday, oldest first.
    private func weighIn(pounds: [Double], email: String, at backend: String) async throws {
        struct Session: Decodable { let token: String }
        func request(_ method: String, _ path: String, _ body: [String: Any], token: String? = nil) throws -> URLRequest {
            var request = URLRequest(url: URL(string: "\(backend)/api/\(path)")!)
            request.httpMethod = method
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request
        }
        let login = try request("POST", "auth/login", ["email": email, "password": "blue kayak river"])
        let token = try JSONDecoder().decode(Session.self, from: await URLSession.shared.data(for: login).0).token
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        for (index, weight) in pounds.enumerated() {
            let day = Calendar.current.date(byAdding: .day, value: index - pounds.count, to: .now)!
            let save = try request("PUT", "weights/\(format.string(from: day))", ["kg": weight / 2.20462], token: token)
            let (_, response) = try await URLSession.shared.data(for: save)
            XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        }
    }

    @MainActor func testWeightAndSameAsYesterday() throws {
        guard testBackend != nil else {
            throw XCTSkip("Set TEST_RUNNER_NUTRIFLOW_API_URL to a test backend to run this.")
        }
        let (name, email) = uniqueAccount("Sam")
        let app = XCUIApplication.fresh()
        app.launchArguments += ["-units", "Metric"]
        app.launch()
        app.signUp(name: name, email: email)

        // The weekly check-in starts by learning: log a weight.
        app.tabBars.buttons["Fuel"].tap()
        app.scrollTo(app.buttons["logWeight"]).tap()
        app.type("76.4", into: app.textFields["weightField"])
        app.buttons["saveWeight"].tap()
        XCTAssertTrue(app.text(containing: "76.4 kg").waitForExistence(timeout: 10), "The card shows the weight")

        // Its timeline: still learning, so it says what it needs; a goal weight can be set.
        app.buttons["weightTimeline"].tap()
        XCTAssertTrue(app.staticTexts["Still learning your trend."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.text(containing: "1 of 6").exists)
        app.scrollTo(app.textFields["goalWeight"])
        app.type("72", into: app.textFields["goalWeight"])
        app.buttons["saveGoalWeight"].tap()
        XCTAssertTrue(app.text(containing: "72 kg").waitForExistence(timeout: 10), "The goal shows in the stats")
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // Yesterday's breakfast, then the same again today in one tap.
        app.swipeDown(); app.swipeDown()
        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: .now)!.formatted(date: .complete, time: .omitted)
        if !app.buttons[yesterday].exists { app.buttons["Week before"].tap() }
        app.buttons[yesterday].tap()
        app.scrollTo(app.buttons["Add to breakfast"]).tap()
        app.quickAddInOpenForm("Overnight oats", calories: "450", protein: "22")
        XCTAssertTrue(app.staticTexts["Overnight oats"].waitForExistence(timeout: 10))
        app.scrollToTop()
        app.buttons["jumpToToday"].tap()
        app.scrollTo(app.buttons["sameAs-Breakfast"]).doubleTap()
        XCTAssertTrue(app.staticTexts["Overnight oats"].waitForExistence(timeout: 10), "Logged today too")
        app.scrollToTop()
        let screen = app.windows.firstMatch
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            .press(forDuration: 0.1, thenDragTo: screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)))
        app.scrollTo(app.staticTexts["Overnight oats"])
        XCTAssertEqual(app.staticTexts.matching(identifier: "Overnight oats").count, 1, "An impatient second tap logs nothing more")
        XCTAssertFalse(app.buttons["sameAs-Breakfast"].exists, "Breakfast is no longer empty")
    }
}
