import Foundation
import Testing
@testable import NutriFlowApp

struct SessionExpiryTests {
    @Test func readsTheExpiryFromTheToken() {
        let exp = Date(timeIntervalSince1970: 1_800_000_000)
        let session = Session(token: token(expiringAt: exp), user: sam)

        #expect(session.expiresAt == exp)
        #expect(!session.isExpired(at: exp.addingTimeInterval(-1)))
        #expect(session.isExpired(at: exp))
    }

    @Test func anUnreadableTokenIsLeftToTheServer() {
        let session = Session(token: "not-a-jwt", user: sam)

        #expect(session.expiresAt == nil)
        #expect(!session.isExpired())
    }
}

/// Each test gets its own Keychain item and defaults, so nothing touches the app's real session.
struct SessionStoreTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "SessionStoreTests.\(UUID().uuidString)")!

    func save(_ session: Session) throws {
        try vault.write(JSONEncoder().encode(session))
    }

    @Test func opensSignedInWithASavedSession() throws {
        try save(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam))
        defer { vault.delete() }

        let store = SessionStore(vault: vault, defaults: defaults)

        #expect(store.user == sam)
        #expect(!store.sessionEnded)
    }

    @Test func anExpiredSessionEndsAndIsRemoved() throws {
        try save(Session(token: token(expiringAt: .now.addingTimeInterval(-60)), user: sam))
        defer { vault.delete() }

        let store = SessionStore(vault: vault, defaults: defaults)

        #expect(store.user == nil)
        #expect(store.sessionEnded)
        #expect(vault.read() == nil)
    }

    @Test func logInSavesTheSessionAndRemembersTheAccount() async throws {
        let server = StubServer(status: 200, json: #"{"user":\#(userJSON),"token":"t0k"}"#)
        let store = SessionStore(api: server.client, vault: vault, defaults: defaults)
        defer { vault.delete() }

        try await store.logIn(email: "  Sam@Example.com ", password: "secret1")

        #expect(store.user?.username == "Sam")
        #expect(store.remembered == RememberedAccount(name: "Sam", email: "sam@example.com"))
        let saved = try JSONDecoder().decode(Session.self, from: try #require(vault.read()))
        #expect(saved.token == "t0k")
        // The email is trimmed and lowercased like the server does.
        #expect(try server.lastBody()["email"] == "sam@example.com")
    }

    @Test func signingOutKeepsTheGreetingUntilNotYou() async throws {
        let api = StubServer(status: 200, json: #"{"user":\#(userJSON),"token":"t0k"}"#).client
        let store = SessionStore(api: api, vault: vault, defaults: defaults)
        try await store.logIn(email: "sam@example.com", password: "secret1")

        store.signOut()

        #expect(store.user == nil)
        #expect(vault.read() == nil)
        #expect(store.remembered?.name == "Sam")
        #expect(SessionStore(vault: vault, defaults: defaults).remembered?.name == "Sam")

        store.forgetRememberedAccount()
        #expect(store.remembered == nil)
        #expect(RememberedAccount.load(from: defaults) == nil)
    }

    @Test func aFailedLogInLeavesYouSignedOut() async {
        let api = StubServer(status: 401, json: #"{"message":"Invalid email or password"}"#).client
        let store = SessionStore(api: api, vault: vault, defaults: defaults)

        await #expect(throws: APIError.self) {
            try await store.logIn(email: "sam@example.com", password: "nope")
        }
        #expect(store.user == nil)
        #expect(store.remembered == nil)
    }
}

struct GreetingTests {
    @Test(arguments: [(5, "Good morning"), (11, "Good morning"), (12, "Good afternoon"), (17, "Good afternoon"), (18, "Good evening"), (2, "Good evening")])
    func greetsByTimeOfDay(hour: Int, greeting: String) {
        #expect(Greeting.forHour(hour) == greeting)
    }
}
