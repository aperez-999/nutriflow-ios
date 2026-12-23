import Foundation
import Testing
@testable import NutriFlowApp

/// The coach that knows the user: what the app tells it, what it remembers, and About you.
struct PersonalCoachTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "PersonalCoachTests.\(UUID().uuidString)")!

    func signedIn(_ server: StubServer) throws -> SessionStore {
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        return SessionStore(api: server.client, vault: vault, defaults: defaults)
    }

    /// The last chat request's body, kept by the stub (other requests don't overwrite it).
    nonisolated final class ChatBody: @unchecked Sendable {
        private let lock = NSLock()
        private var data: Data?
        func keep(_ body: Data?) { lock.withLock { data = body } }
        var object: [String: Any]? {
            lock.withLock { data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } }
        }
    }

    @Test func sendsTheTimeZoneAndTheVerdictOnScreen_andShowsWhatWasRemembered() async throws {
        let chat = ChatBody()
        let server = StubServer { request in
            switch request.url?.path() {
            case "/api/ai/chat":
                chat.keep(request.httpBody)
                return (200, Data(#"{"content":"Got it, no dairy in your plans.","suggestions":[],"source":"groq","remembered":"Lactose intolerant"}"#.utf8))
            case "/api/chat/conversations":
                return (200, Data(#"{"conversations":[]}"#.utf8))
            default:
                return (200, Data("{}".utf8))
            }
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let coach = CoachStore(session: session, library: LibraryStore(session: session))
        await coach.load()

        await coach.send("I'm lactose intolerant")

        let context = try #require(chat.object?["context"] as? [String: Any])
        #expect(context["timeZone"] as? String == TimeZone.current.identifier)
        #expect(context["userName"] as? String == "Sam")
        #expect(context["verdict"] as? Bool == false, "The app shows no verdict, so the coach leaves it out")
        #expect(coach.remembered?.text == "Lactose intolerant")
        #expect(coach.remembered?.conversationID == coach.activeID)
        #expect(coach.active?.messages.last?.content == "Got it, no dairy in your plans.", "The note isn't part of the reply")
    }

    @Test func aReplyWithoutANoteClearsTheLastOne() async throws {
        let server = StubServer { request in
            request.url?.path() == "/api/ai/chat"
                ? (200, Data(#"{"content":"Eat 30 g of protein.","suggestions":[],"source":"groq"}"#.utf8))
                : (200, Data(#"{"conversations":[]}"#.utf8))
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let coach = CoachStore(session: session, library: LibraryStore(session: session))
        await coach.load()

        await coach.send("What should I eat?")

        #expect(coach.remembered == nil)
    }

    @Test func aboutComesFromTheServer_andOldSavedSessionsStillOpen() throws {
        let fromServer = #"{"_id":"u1","username":"Sam","email":"sam@example.com","goals":{"dailyCalories":2200,"dailyProtein":140,"weeklyWorkouts":4},"about":{"goal":null,"diet":["Vegetarian"],"injuries":"","note":""}}"#
        let user = try JSONDecoder().decode(User.self, from: Data(fromServer.utf8))
        #expect(user.about.goal == nil)
        #expect(user.about.diet == ["Vegetarian"])
        #expect(!user.about.isEmpty)

        let savedBeforeAbout = #"{"_id":"u1","username":"Sam","email":"sam@example.com","goals":{"dailyCalories":2200,"dailyProtein":140,"weeklyWorkouts":4}}"#
        #expect(try JSONDecoder().decode(User.self, from: Data(savedBeforeAbout.utf8)).about.isEmpty)
    }
}
