import Foundation
import Testing
@testable import NutriFlowApp

/// One tap is one entry, whatever the connection does: a lost answer, a slow one, a reload in
/// the middle, or a change made while something is on its way.
@MainActor
struct LoggedOnceTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "LoggedOnceTests.\(UUID().uuidString)")!
    let diary = Diary()

    /// The diary on the server. Like the real one, it answers an entry it already has with the
    /// one it has.
    nonisolated final class Diary: @unchecked Sendable {
        private let lock = NSLock()
        private var entries: [[String: Any]] = []
        private var failures: [Int] = []
        private var savedCheckIns: [[String: Any]] = []
        private var refusesPlans = false

        var foods: [String] { lock.withLock { entries.compactMap { $0["foodName"] as? String } } }
        var meals: [String] { lock.withLock { entries.compactMap { $0["mealType"] as? String } } }
        var cups: [Int] { lock.withLock { savedCheckIns.compactMap { $0["waterCups"] as? Int } } }

        /// The next logs are saved, but these statuses come back instead (see `StubServer`).
        func loseAnswers(_ statuses: Int...) { lock.withLock { failures = statuses } }
        func refusePlans(_ refuses: Bool) { lock.withLock { refusesPlans = refuses } }

        func answer(_ request: URLRequest) -> (Int, Data) {
            lock.withLock {
                let path = request.url?.path() ?? "", method = request.httpMethod ?? "GET"
                var body = request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
                if path.hasPrefix("/api/plans/") { return refusesPlans ? (503, Data("{}".utf8)) : (200, Data("{}".utf8)) }
                if path.hasPrefix("/api/checkins/") {
                    body["dayKey"] = String(path.dropFirst("/api/checkins/".count))
                    savedCheckIns.append(body)
                    return (200, json(body))
                }
                guard path.hasPrefix("/api/diets") else { return (200, Data("[]".utf8)) }
                let id = String(path.dropFirst("/api/diets".count).dropFirst())
                switch method {
                case "GET":
                    return (200, json(entries))
                case "POST":
                    let failure = failures.isEmpty ? nil : failures.removeFirst()
                    if failure == 500 || failure == 400 { return (failure!, Data("{}".utf8)) }
                    let known = (body["externalId"] as? String).flatMap { key in entries.first { $0["externalId"] as? String == key } }
                    if known == nil {
                        body["_id"] = "m\(entries.count + 1)"
                        entries.append(body)
                    }
                    return failure.map { ($0, Data()) } ?? (201, json(known ?? body))
                case "PUT":
                    guard let index = entries.firstIndex(where: { $0["_id"] as? String == id }) else { return (400, Data("{}".utf8)) }
                    entries[index].merge(body) { $1 }
                    return (200, json(entries[index]))
                default:
                    guard let index = entries.firstIndex(where: { $0["_id"] as? String == id }) else { return (404, Data("{}".utf8)) }
                    entries.remove(at: index)
                    return (200, Data("{}".utf8))
                }
            }
        }

        private func json(_ value: Any) -> Data { try! JSONSerialization.data(withJSONObject: value) }
    }

    private func signedIn(_ server: StubServer) throws -> SessionStore {
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        return SessionStore(api: server.client, vault: vault, defaults: defaults)
    }

    private var server: StubServer { StubServer { [diary] in diary.answer($0) } }

    private func oats(_ kind: Meal.Kind = .breakfast) -> NewMeal {
        NewMeal(date: DayKey(.now).storedDate(), mealType: kind, foodName: "Oats", calories: 300, protein: 10, carbs: 50, fats: 6)
    }

    // MARK: Lost and late answers

    /// The connection drops (or nothing comes back in time) after the server saved the food.
    @Test(arguments: [-1, -2]) func aLostAnswerIsNotASecondBreakfast(failure: Int) async throws {
        defer { vault.delete() }
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(failure)
        _ = try await today.log(oats())
        #expect(today.meals.count == 1)
        await today.sendPending()
        #expect(diary.foods == ["Oats"])
        #expect(today.meals.map(\.id) == ["m1"])
        await today.load()
        #expect(today.meals.count == 1)
    }

    /// A reload that lands between the save and its answer already has the food.
    @Test func aReloadBeforeTheAnswerShowsItOnce() async throws {
        defer { vault.delete() }
        let server = server
        server.delay = { $0.httpMethod == "POST" ? 0.6 : 0 }
        let today = TodayStore(session: try signedIn(server))
        async let logged = today.log(oats())
        try await Task.sleep(for: .milliseconds(150))
        await today.load()
        _ = try await logged
        #expect(today.meals.map(\.id) == ["m1"])
    }

    /// A reload that read the diary before the save doesn't take the food off the screen, which
    /// invites logging it again.
    @Test func aReloadFromBeforeTheSaveKeepsIt() async throws {
        defer { vault.delete() }
        let server = server
        server.delay = { $0.httpMethod == "GET" ? 0.5 : 0 }
        let today = TodayStore(session: try signedIn(server))
        async let reload: Void = today.load()
        try await Task.sleep(for: .milliseconds(150))
        _ = try await today.log(oats())
        await reload
        #expect(today.meals.map(\.id) == ["m1"])
    }

    /// A reload while waiting logs are being sent: each shows once, on the way and after.
    @Test func aReloadWhileSendingShowsItOnce() async throws {
        defer { vault.delete() }
        let server = server
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(0)
        _ = try await today.log(oats())
        server.delay = { $0.httpMethod == "POST" ? 0.6 : 0 }
        async let sending: Void = today.sendPending()
        try await Task.sleep(for: .milliseconds(150))
        await today.load()
        #expect(today.meals.count == 1)
        await sending
        #expect(today.meals.map(\.id) == ["m1"])
        #expect(today.pendingCount == 0)
    }

    // MARK: What waits is never lost

    @Test func aServerErrorKeepsWhatWaitsAndARefusalDropsIt() async throws {
        defer { vault.delete() }
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(0, 500)
        _ = try await today.log(oats())
        await today.sendPending()
        #expect(today.pendingCount == 1, "A server having a bad moment is not a refusal")
        #expect(today.meals.count == 1)
        diary.loseAnswers(400)
        await today.sendPending()
        #expect(today.pendingCount == 0)
        #expect(today.meals.isEmpty)
    }

    /// The session ran out before it could go: it's still there after logging in again. Logging
    /// out on purpose takes it with the rest of the account's data.
    @Test func whatWaitsOutlivesAnEndedSession() async throws {
        defer { vault.delete() }
        let user = User(id: "waits-\(UUID().uuidString)", username: "Sam", email: "sam@example.com", goals: sam.goals)
        let unsent = DiskCache.unsent(user.id)
        defer { unsent.clear() }
        func session(_ server: StubServer) throws -> SessionStore {
            try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: user)))
            return SessionStore(api: server.client, vault: vault, defaults: defaults)
        }
        let offline = TodayStore(session: try session(StubServer(status: 0, json: "")), unsent: unsent)
        _ = try await offline.log(oats())

        let ended = try session(StubServer(status: 401, json: "{}"))
        let expired = TodayStore(session: ended, unsent: unsent)
        await expired.sendPending()
        #expect(ended.user == nil)

        let again = try session(server)
        let today = TodayStore(session: again, unsent: unsent)
        #expect(today.pendingCount == 1)
        await today.load()
        #expect(diary.foods == ["Oats"])
        #expect(today.meals.count == 1)

        unsent.save(Outbox(items: [.meal(id: Outbox.newID(), oats())]), "outbox")
        again.signOut()
        #expect(unsent.load(Outbox.self, "outbox") == nil)
    }

    // MARK: Changes while it's on its way

    @Test func deletingWhileItIsSentDeletesIt() async throws {
        defer { vault.delete() }
        let server = server
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(0, 0)
        let first = try await today.log(oats())
        _ = try await today.log(oats(.lunch))
        server.delay = { $0.httpMethod == "POST" ? 0.4 : 0 }
        async let sending: Void = today.sendPending()
        try await Task.sleep(for: .milliseconds(150))
        try await today.delete(first)
        await sending
        #expect(diary.meals == ["Lunch"], "The deleted one is gone and the other one still went")
        #expect(today.meals.map(\.mealType) == [.lunch])
    }

    @Test func editingWhileItIsSentKeepsTheEdit() async throws {
        defer { vault.delete() }
        let server = server
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(0)
        let shown = try await today.log(oats())
        server.delay = { $0.httpMethod == "POST" ? 0.4 : 0 }
        async let sending: Void = today.sendPending()
        try await Task.sleep(for: .milliseconds(150))
        try await today.update(shown, with: MealChange(calories: 420))
        await sending
        #expect(today.meals.map(\.calories) == [420])
        // An edit sheet opened on the stand-in still finds the food once it was sent.
        try await today.update(shown, with: MealChange(calories: 500))
        #expect(today.meals.map(\.calories) == [500])
        await today.load()
        #expect(today.meals.map(\.calories) == [500])
    }

    @Test func aWaitingFoodMovesToAnotherMeal() async throws {
        defer { vault.delete() }
        let today = TodayStore(session: try signedIn(server))
        diary.loseAnswers(0)
        let shown = try await today.log(oats())
        try await today.move([shown], to: .lunch)
        #expect(today.meals.map(\.mealType) == [.lunch])
        await today.sendPending()
        #expect(diary.meals == ["Lunch"])
    }

    /// Already deleted on the website: it's gone, which is what was asked.
    @Test func deletingWhatIsAlreadyGoneIsFine() async throws {
        defer { vault.delete() }
        let session = try signedIn(server)
        let today = TodayStore(session: session), other = TodayStore(session: session)
        _ = try await today.log(oats())
        await other.load()
        try await other.delete(try #require(other.meals.first))
        try await today.delete(try #require(today.meals.first))
        #expect(today.meals.isEmpty)
    }

    // MARK: Check-in and water

    @Test func quickWaterTapsEndOnTheLastOne() async throws {
        defer { vault.delete() }
        let server = server
        let today = TodayStore(session: try signedIn(server))
        try await today.save(.starting(on: today.today))
        server.delay = { $0.httpMethod == "PUT" ? 0.5 : 0 }
        today.setWater(cups: 5)
        // The next tap comes while the first is being saved.
        try await Task.sleep(for: .milliseconds(850))
        today.setWater(cups: 6)
        try await Task.sleep(for: .milliseconds(100))
        #expect(today.waterToday == 6)
        try await Task.sleep(for: .milliseconds(1600))
        #expect(today.waterToday == 6)
        #expect(diary.cups.last == 6)
        #expect(today.pendingCount == 0)
    }

    /// Checked in offline, then again once online: the older one doesn't go over the newer.
    @Test func anOlderCheckInNeverGoesOverANewerOne() async throws {
        defer { vault.delete() }
        let network = OfflineTests.Switch()
        let server = StubServer { [diary] in network.online ? diary.answer($0) : (0, Data()) }
        let today = TodayStore(session: try signedIn(server))
        var checkIn = CheckIn.starting(on: today.today)
        checkIn.waterCups = 2
        try await today.save(checkIn)
        #expect(today.pendingCount == 1)
        network.online = true
        checkIn.waterCups = 7
        try await today.save(checkIn)
        #expect(today.pendingCount == 0)
        await today.sendPending()
        #expect(diary.cups == [7])
        #expect(today.waterToday == 7)
    }

    // MARK: Plans

    /// The meal went in but marking the plan failed: logging it again finds the same meal.
    @Test func aPlannedMealLogsOnce() async throws {
        defer { vault.delete() }
        let session = try signedIn(server)
        let today = TodayStore(session: session), library = LibraryStore(session: session)
        let plan = SavedPlan.new(kind: .meal, title: "Meals", items: [PlanItem(fields: ["foodName": .string("Oats"), "mealType": .string("Breakfast")])])
        try await library.add(plan)
        diary.refusePlans(true)
        try? await library.log(itemAt: 0, of: plan, into: today)
        diary.refusePlans(false)
        try await library.log(itemAt: 0, of: plan, into: today)
        #expect(diary.foods.count == 1)
        #expect(today.meals.count == 1)
        #expect(library.plans.first?.items[0].isCompleted == true)
    }
}
