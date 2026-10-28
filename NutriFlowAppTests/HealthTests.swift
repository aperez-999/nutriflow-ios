import Foundation
import HealthKit
import Testing
@testable import NutriFlowApp

struct HealthMathTests {
    let start = date("2026-10-27T03:00:00.000Z")

    func interval(_ fromHour: Double, _ toHour: Double) -> DateInterval {
        DateInterval(start: start.addingTimeInterval(fromHour * 3600), end: start.addingTimeInterval(toHour * 3600))
    }

    @Test func countsOverlappingSleepOnce() {
        // A watch and a phone both logged most of the night, with a gap at 4 to 4:30.
        let hours = HealthMath.asleepHours([interval(0, 4), interval(0.5, 3), interval(4.5, 7.5), interval(7, 7.25)])
        #expect(hours == 7)
        #expect(HealthMath.asleepHours([]) == 0)
    }

    @Test func comparesTodayWithTheUsual() {
        let month = Array(repeating: 60.0, count: 12)
        #expect(HealthMath.change(today: [48], baseline: month, minimumBaseline: 10, relative: true) == -20)
        #expect(HealthMath.change(today: [62, 64], baseline: [55, 57, 56, 55, 57], minimumBaseline: 5, relative: false) == 7)
    }

    @Test func needsAMonthBeforeSayingWhatUsualIs() {
        #expect(HealthMath.change(today: [48], baseline: [60, 60], minimumBaseline: 10, relative: true) == nil)
        #expect(HealthMath.change(today: [], baseline: Array(repeating: 60, count: 12), minimumBaseline: 10, relative: true) == nil)
    }
}

struct HealthSignalsTests {
    let today = DayKey(rawValue: "2026-10-27")!
    let measured = HealthSignals(sleepHours: 7.3, hrvChange: -18.4, restingHrChange: 6)

    @Test func aNewCheckInTakesLastNightsSleep() {
        let filled = measured.applied(to: .starting(on: today), keepingSleep: false)
        #expect(filled.sleepHours == 7.5, "Rounded to the slider's half hours")
        #expect(filled.hrvChange == -18.4)
        #expect(filled.restingHrChange == 6)
        #expect(HealthSignals(sleepHours: 1.2).applied(to: .starting(on: today), keepingSleep: false).sleepHours == 3)
    }

    @Test func anEditKeepsTheSleepThePersonSet() {
        var checkIn = CheckIn.starting(on: today)
        checkIn.sleepHours = 9
        #expect(measured.applied(to: checkIn, keepingSleep: true).sleepHours == 9)
    }

    @Test func saysWhatWasMeasuredInPlainWords() {
        #expect(measured.summary == "7 h 18 min asleep. HRV 18% under your usual. Resting heart rate 6 bpm above your usual.")
        #expect(HealthSignals(hrvChange: 0.2).summary == "HRV right at your usual.")
        #expect(HealthSignals.none.summary == nil)
    }

    @Test func aRoughMorningLowersTheVerdictAndSaysWhy() {
        let now = date("2026-10-27T13:00:00.000Z")
        let felt = CheckIn(dayKey: today, sleepHours: 7.5, energy: 4, soreness: 2, waterCups: 6)
        let rough = measured.applied(to: felt, keepingSleep: true)
        let before = Readiness(meals: [], workouts: [], checkIn: felt, now: now, calendar: newYork)
        let after = Readiness(meals: [], workouts: [], checkIn: rough, now: now, calendar: newYork)
        #expect(after.factors.bodyScore == (before.factors.bodyScore ?? 0) - 15)
        #expect(after.score < before.score)
        #expect(after.shortRecommendation == "Your HRV is 18% under your usual, a sign your body is still recovering. Keep today easy.")
    }

    @Test func fuelSaysWhichHeartNumberMovedTheCarbs() {
        let goals = User.Goals(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 4)
        let rough = measured.applied(to: .starting(on: today), keepingSleep: true)
        #expect(FuelTargets.note(goals: goals, level: .low, checkIn: rough)
                == "Your HRV is 18% under your usual. Recovery day: 30 g fewer carbs. Protein stays the same to help you recover.")
        let restingOnly = CheckIn(dayKey: today, sleepHours: 5, energy: 2, soreness: 4, waterCups: 2, restingHrChange: 6.4)
        #expect(FuelTargets.note(goals: goals, level: .low, checkIn: restingOnly)?.hasPrefix("Your resting heart rate is 6 beats above your usual. Recovery day") == true)
        let fresh = CheckIn(dayKey: today, sleepHours: 8, energy: 5, soreness: 1, waterCups: 8, hrvChange: 12)
        #expect(FuelTargets.note(goals: goals, level: .high, checkIn: fresh)?.hasPrefix("Your HRV is 12% above your usual. Push day") == true)
        #expect(FuelTargets.note(goals: goals, level: .high, checkIn: rough)?.hasPrefix("Push day") == true,
                "A number that points the other way isn't given as the reason")
    }

    @Test func aHandTypedCheckInSendsNoHeartNumbers() throws {
        let body = try JSONSerialization.jsonObject(with: JSONEncoder().encode(CheckIn.starting(on: today).body)) as? [String: Any]
        #expect(body?.keys.sorted() == ["energy", "sleepHours", "soreness", "waterCups"])
    }
}

struct HealthWorkoutTests {
    func recorded(_ activity: HKWorkoutActivityType, minutes: Double, calories: Double?) -> NewWorkout {
        HealthWorkout(id: UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!, activity: activity,
                      start: date("2026-10-27T11:00:00.000Z"), duration: minutes * 60, activeCalories: calories).newWorkout
    }

    @Test func aWatchRunBecomesASession() {
        let run = recorded(.running, minutes: 44.6, calories: 480.4)
        #expect(run.type == .cardio)
        #expect(run.workoutName == "Run")
        #expect(run.duration == 45)
        #expect(run.caloriesBurned == 480)
        #expect(run.intensity == .high)
        #expect(run.externalId == "apple-health:6F9619FF-8B86-D011-B42D-00C04FC964FF")
    }

    @Test func effortComesFromCaloriesAMinute() {
        #expect(recorded(.traditionalStrengthTraining, minutes: 50, calories: 350).intensity == .medium)
        #expect(recorded(.walking, minutes: 40, calories: 160).intensity == .low)
        #expect(recorded(.yoga, minutes: 30, calories: nil).intensity == .medium)
        #expect(recorded(.yoga, minutes: 30, calories: nil).type == .flexibility)
        #expect(recorded(.tennis, minutes: 60, calories: 500).type == .sports)
        #expect(recorded(.fishing, minutes: 60, calories: 100).workoutName == "Workout")
    }
}

/// Importing against a fake API: only what's new is sent, and nothing is added twice.
struct HealthImportTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "HealthImportTests.\(UUID().uuidString)")!

    struct FakeHealth: HealthReading {
        let workouts: [HealthWorkout]
        func signals(now: Date) async -> HealthSignals { .none }
        func newWorkouts(after anchor: Data?) async throws -> (workouts: [HealthWorkout], anchor: Data?) { (workouts, nil) }
    }

    nonisolated final class Posts: @unchecked Sendable {
        private let lock = NSLock()
        private var ids: [String] = []
        func add(_ id: String) { lock.withLock { ids.append(id) } }
        var all: [String] { lock.withLock { ids } }
    }

    let already = UUID()
    let new = UUID()

    func healthWorkout(_ id: UUID) -> HealthWorkout {
        HealthWorkout(id: id, activity: .running, start: date("2026-10-27T11:00:00.000Z"), duration: 1800, activeCalories: 300)
    }

    func makeStore(_ server: StubServer) throws -> TodayStore {
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        let session = SessionStore(api: server.client, vault: vault, defaults: defaults)
        return TodayStore(session: session, health: FakeHealth(workouts: [healthWorkout(already), healthWorkout(new)]))
    }

    @Test func sendsOnlyWorkoutsNotLoggedYet() async throws {
        let posts = Posts()
        let existing = #"{"_id":"w1","date":"2026-10-27T11:00:00.000Z","type":"Cardio","workoutName":"Run","duration":30,"caloriesBurned":300,"intensity":"High","externalId":"apple-health:\#(already.uuidString)"}"#
        let server = StubServer { request in
            switch (request.httpMethod, request.url?.path()) {
            case ("GET", "/api/workouts"): return (200, Data("[\(existing)]".utf8))
            case ("GET", _): return (200, Data("[]".utf8))
            case ("POST", "/api/workouts"):
                let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
                let id = body?["externalId"] as? String ?? ""
                posts.add(id)
                return (201, Data(#"{"_id":"w2","date":"2026-10-27T11:00:00.000Z","type":"Cardio","workoutName":"Run","duration":30,"caloriesBurned":300,"intensity":"Medium","externalId":"\#(id)"}"#.utf8))
            default: return (404, Data())
            }
        }
        defer { vault.delete() }
        let store = try makeStore(server)

        await store.load()
        await store.importFromHealth()
        await store.importFromHealth()

        #expect(posts.all == ["apple-health:\(new.uuidString)"], "Sent once, and never the one already logged")
        #expect(store.workouts.map(\.id).sorted() == ["w1", "w2"])
        #expect(store.workouts.allSatisfy { $0.isFromHealth })
    }

    @Test func aRefusedImportAddsNothing() async throws {
        let server = StubServer { request in
            request.httpMethod == "GET" ? (200, Data("[]".utf8)) : (500, Data(#"{"message":"Server error"}"#.utf8))
        }
        defer { vault.delete() }
        let store = try makeStore(server)

        await store.load()
        await store.importFromHealth()

        #expect(store.workouts.isEmpty)
    }
}
