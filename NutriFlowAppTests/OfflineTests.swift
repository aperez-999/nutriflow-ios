import Foundation
import Testing
@testable import NutriFlowApp

/// Logging with no signal: it shows at once, waits on the phone, and goes out once there's a
/// connection, taking the place of its stand-in.
@MainActor
struct OfflineTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "OfflineTests.\(UUID().uuidString)")!

    nonisolated final class Switch: @unchecked Sendable {
        private let lock = NSLock()
        private var value = false
        var online: Bool {
            get { lock.withLock { value } }
            set { lock.withLock { value = newValue } }
        }
    }

    @Test func aMealLoggedOfflineIsSentLater() async throws {
        let network = Switch()
        let server = StubServer { request in
            guard network.online else { return (0, Data()) }
            return request.url?.path() == "/api/diets" && request.httpMethod == "POST"
                ? (201, Data(#"{"_id":"m7","date":"2026-12-07T12:00:00.000Z","mealType":"Lunch","foodName":"Wrap","calories":450,"protein":30,"carbs":40,"fats":15}"#.utf8))
                : (200, Data("[]".utf8))
        }
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        defer { vault.delete() }
        let session = SessionStore(api: server.client, vault: vault, defaults: defaults)
        let today = TodayStore(session: session)

        let shown = try await today.log(NewMeal(date: .now, mealType: .lunch, foodName: "Wrap", calories: 450, protein: 30, carbs: 40, fats: 15))
        #expect(Outbox.isPending(shown.id))
        #expect(today.meals.map(\.foodName) == ["Wrap"])
        #expect(today.pendingCount == 1)

        // Still offline: nothing is lost.
        await today.sendPending()
        #expect(today.pendingCount == 1)

        // Edited before it went: the edit goes with it.
        try await today.update(shown, with: MealChange(calories: 500))
        network.online = true
        await today.sendPending()
        #expect(today.pendingCount == 0)
        #expect(today.meals.map(\.id) == ["m7"])
        #expect(try server.lastBodyObject()["calories"] as? Double == 500)
    }

    @Test func aMealDeletedBeforeItWentIsNeverSent() async throws {
        let server = StubServer { _ in (0, Data()) }
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        defer { vault.delete() }
        let today = TodayStore(session: SessionStore(api: server.client, vault: vault, defaults: defaults))
        let shown = try await today.log(NewMeal(date: .now, mealType: .lunch, foodName: "Apple", calories: 95, protein: 0, carbs: 25, fats: 0))
        try await today.delete(shown)
        #expect(today.pendingCount == 0)
        #expect(today.meals.isEmpty)
    }
}
