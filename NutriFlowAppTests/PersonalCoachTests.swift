import Foundation
import Testing
@testable import NutriFlowApp

/// The coach that knows the person: what the app tells it, what it remembers, and About you.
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

        await coach.send("I'm lactose intolerant", verdict: .init(level: .low, score: 41))

        let context = try #require(chat.object?["context"] as? [String: Any])
        #expect(context["timeZone"] as? String == TimeZone.current.identifier)
        #expect(context["userName"] as? String == "Sam")
        let verdict = try #require(context["verdict"] as? [String: Any])
        #expect(verdict["level"] as? String == "low")
        #expect(verdict["score"] as? Int == 41)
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

struct ReadinessBreakdownTests {
    let now = date("2026-10-27T18:00:00.000Z")
    let today = DayKey(rawValue: "2026-10-27")!

    @Test func thePartsAddUpToTheScore() {
        let checkIn = CheckIn(dayKey: today, sleepHours: 7.5, energy: 4, soreness: 2, waterCups: 6, hrvChange: -18)
        let readiness = Readiness(meals: [meal("2026-10-27T16:00:00.000Z", calories: 700, protein: 40)],
                                  workouts: [workout("2026-10-27T12:00:00.000Z", minutes: 50)],
                                  checkIn: checkIn, now: now, calendar: newYork)
        let breakdown = ReadinessBreakdown(readiness: readiness, checkIn: checkIn)

        #expect(breakdown.fromLogs.map(\.title) == ["Recovery from training", "Food", "Consistency"])
        #expect(breakdown.fromLogs.map(\.maximum) == [30, 40, 30])
        let body = try! #require(breakdown.fromCheckIn)
        #expect(jsRound(Double(breakdown.logPoints) * 0.65 + Double(body.points) * 0.35) == readiness.score)
        #expect(breakdown.fromLogs[0].explanation == "Last session 6 h ago.")
        #expect(breakdown.fromLogs[1].explanation == "1 meal today. Lately about 700 kcal and 40 g protein a day.")
        #expect(breakdown.fromLogs[2].explanation == "1 workout in 7 days. Logged 1 day in a row.")
        #expect(body.explanation == "Slept 7.5 h, energy 4 of 5, soreness 2 of 5. HRV 18% under your usual.")
        #expect(breakdown.blend == "Your logs count for 65% of the score and your check-in for 35%.")
    }

    @Test func withoutACheckInTheLogsDecideAlone() {
        let readiness = Readiness(meals: [], workouts: [], checkIn: nil, now: now, calendar: newYork)
        let breakdown = ReadinessBreakdown(readiness: readiness, checkIn: nil)

        #expect(breakdown.fromCheckIn == nil)
        #expect(breakdown.logPoints == readiness.score)
        #expect(breakdown.fromLogs[0].explanation == "No workout in a while, so you're fresh.")
        #expect(breakdown.fromLogs[1].explanation == "Nothing logged today, and nothing in the days before.")
        #expect(breakdown.fromLogs[2].explanation == "No workouts in 7 days. Nothing logged in a row yet.")
        #expect(breakdown.blend == "No check-in today, so your logs decide the score on their own.")
    }
}
