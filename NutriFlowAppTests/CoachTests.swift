import Foundation
import Testing
@testable import NutriFlowApp

/// A real training-plan reply's shape: a readable overview, then the plan in a JSON block.
let planReply = """
**Weekly Overview**

**Monday – Full-Body Strength (45 min)**
Compound lifts.

```json
[
  {
    "title": "Monday – Full-Body Strength",
    "duration": 45,
    "intensity": "moderate",
    "focusAreas": ["full body"],
    "exercises": [
      {"name": "Barbell Squat", "sets": 3, "reps": 8-12, "interval": null},
      {"name": "Plank", "sets": 3, "reps": 60 seconds},
    ],
    "description": "Compound lifts to rebuild strength.",
    "calories": 300-400,
  },
  {"title": "Wednesday – HIIT Cardio", "duration": 20, "intensity": "High", "focusAreas": "cardio, conditioning", "exercises": []}
]
```
"""

struct PlanParserTests {
    @Test func readsTheSessionsDespiteLooseJSON() throws {
        let sessions = try #require(PlanParser.trainingSessions(in: planReply))

        #expect(sessions.count == 2)
        #expect(sessions[0].title == "Monday - Full-Body Strength")
        #expect(sessions[0].minutes == 45)
        #expect(sessions[0].intensity == .medium)
        #expect(sessions[0].exercises == [.init(name: "Barbell Squat", detail: "3 × 8-12"), .init(name: "Plank", detail: "3 × 60 seconds")])
        #expect(sessions[0].caloriesBurned == 350)
        #expect(sessions[0].workoutKind == .strength)
        #expect(sessions[1].focusAreas == ["cardio", "conditioning"])
        #expect(sessions[1].workoutKind == .cardio)
        #expect(sessions[1].intensity == .high)
    }

    @Test func plainTextIsNotAPlan() {
        #expect(PlanParser.trainingSessions(in: "Rest today and walk.") == nil)
    }

    @Test func namesAndSumsUpAPlan() throws {
        let sessions = try #require(PlanParser.trainingSessions(in: planReply))
        #expect(SavedPlan.trainingTitle(for: sessions) == "Full body week")
        #expect(PlanParser.trainingSummary(sessions).hasPrefix("Your week is ready: **2 sessions, 65 min in total**."))
    }

    @Test func readsAMealPlan() throws {
        let reply = """
        **Daily Meal Plan**
        Target: 2,200 calories
        - Breakfast: Greek yogurt with berries and oats
        - Lunch: Chicken rice bowl
          with greens
        **Dinner:** Salmon, potatoes and broccoli
        - Snacks: Apple and peanut butter
        Why: protein at every meal.
        """
        let plan = try #require(PlanParser.mealPlan(in: reply))

        #expect(plan.title == "Daily Meal Plan")
        #expect(plan.items.map(\.mealType) == [.breakfast, .lunch, .dinner, .snack])
        #expect(plan.items[1].foodName == "Chicken rice bowl with greens")
        #expect(plan.items[2].foodName == "Salmon, potatoes and broccoli")
        #expect(plan.calories == 2200, "Thousands separators don't split the number")
    }
}

struct PlanItemTests {
    /// Marking an item logged must keep the fields only the website uses.
    @Test func markingLoggedKeepsEverythingElse() throws {
        var item = PlanItem(fields: ["title": .string("Run"), "videoId": .string("abc"), "duration": .number(30)])
        item.markCompleted(recordId: "w9", at: Date(timeIntervalSince1970: 0))

        #expect(item.isCompleted)
        #expect(item.fields["videoId"] == .string("abc"))
        #expect(item.fields["completedAt"] == .string("1970-01-01T00:00:00.000Z"))
        let data = try JSONEncoder().encode(item.fields)
        #expect(try JSONDecoder().decode([String: JSONValue].self, from: data) == item.fields)
    }
}

struct ConversationTests {
    @Test func titlesComeFromTheFirstQuestion() {
        let at = Date()
        #expect(Conversation.title(for: []) == "New chat")
        #expect(Conversation.title(for: [.init(role: .user, content: "Short one", createdAt: at)]) == "Short one")
        let long = "How should I eat around my long run on Saturday morning this week?"
        #expect(Conversation.title(for: [.init(role: .user, content: long, createdAt: at)]) == "How should I eat around my long run on…")
    }

    @Test func chipsShowLabelsButSendPrompts() {
        #expect(CoachAction.label(for: "Generate Weekly Plan") == "Plan my training week")
        #expect(CoachAction.isTrainingPlanRequest(CoachAction.prompt(for: "Generate Weekly Plan")))
        #expect(CoachAction.isMealPlanRequest(CoachAction.prompt(for: "Make it vegetarian")))
        #expect(CoachAction.prompt(for: "Is coffee ok?") == "Is coffee ok?")
        #expect(CoachAction.chips(from: ["A", "B", "a", "C", "D", "E"]) == ["A", "B", "C", "D"])
    }
}

/// The coach and library against a fake API: what reaches the server.
struct CoachStoreTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "CoachStoreTests.\(UUID().uuidString)")!

    func signedIn(_ server: StubServer) throws -> SessionStore {
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        return SessionStore(api: server.client, vault: vault, defaults: defaults)
    }

    @Test func aPlanRequestSavesThePlanAndTheConversation() async throws {
        let paths = PathLog()
        let reply = try JSONEncoder().encode(["content": planReply, "source": "groq"])
        let server = StubServer { request in
            paths.add("\(request.httpMethod ?? "") \(request.url?.path() ?? "")")
            switch request.url?.path() {
            case "/api/ai/chat":
                return (200, reply)
            case "/api/chat/conversations":
                return (200, Data(#"{"conversations":[]}"#.utf8))
            default:
                return (200, Data("{}".utf8))
            }
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let library = LibraryStore(session: session)
        let coach = CoachStore(session: session, library: library)
        await coach.load()

        await coach.send("Generate Weekly Plan")

        let messages = try #require(coach.active?.messages)
        #expect(messages.map(\.role) == [.user, .assistant])
        #expect(messages[0].content == "Plan my training week")
        #expect(messages[1].content.hasPrefix("Your week is ready"))
        #expect(coach.active?.title == "Plan my training week")
        #expect(library.plans.first?.title == "Full body week")
        #expect(library.plans.first?.items.count == 2)
        let logged = paths.all
        #expect(logged.contains { $0.hasPrefix("PUT /api/plans/plan-") })
        #expect(logged.last?.hasPrefix("PUT /api/chat/conversations/conversation-") == true)
        #expect(!coach.isAwaitingReply)
    }

    @Test func loggingAPlanSessionMarksItOnThePlan() async throws {
        let server = StubServer { request in
            request.url?.path() == "/api/workouts"
                ? (201, Data(#"{"_id":"w42","date":"2026-10-27T16:00:00.000Z","type":"Cardio","workoutName":"Wednesday - HIIT Cardio","duration":20,"caloriesBurned":160,"intensity":"High"}"#.utf8))
                : (200, Data("{}".utf8))
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let library = LibraryStore(session: session)
        let today = TodayStore(session: session)
        let sessions = try #require(PlanParser.trainingSessions(in: planReply))
        let plan = SavedPlan.new(kind: .training, title: "Week", items: sessions)
        try await library.add(plan)

        try await library.log(itemAt: 1, of: plan, into: today)

        #expect(today.workouts.map(\.id) == ["w42"])
        #expect(library.plans.first?.items[1].isCompleted == true)
        #expect(library.plans.first?.items[0].isCompleted == false)
        let body = try server.lastBodyObject()
        let items = try #require(body["items"] as? [[String: Any]])
        #expect(items[1]["completedRecordId"] as? String == "w42")
        #expect(items[1]["videoId"] != nil, "The website's fields go back unchanged")
    }
}

/// Requests seen by a stub server, from its loading thread.
nonisolated final class PathLog: @unchecked Sendable {
    private let lock = NSLock()
    private var paths: [String] = []
    func add(_ path: String) { lock.withLock { paths.append(path) } }
    var all: [String] { lock.withLock { paths } }
}
