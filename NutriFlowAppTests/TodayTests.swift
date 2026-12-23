import Foundation
import Testing
@testable import NutriFlowApp

/// New York, like the parity fixtures, so day boundaries are predictable.
let newYork: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}()

func date(_ iso: String) -> Date {
    try! Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(iso)
}

func meal(_ iso: String, calories: Double = 500, protein: Double = 30, id: String = UUID().uuidString) -> Meal {
    Meal(id: id, date: date(iso), mealType: .lunch, foodName: "Food", calories: calories, protein: protein, carbs: 0, fats: 0)
}

func workout(_ iso: String, minutes: Double = 45, id: String = UUID().uuidString) -> Workout {
    Workout(id: id, date: date(iso), type: .strength, workoutName: "Squat", duration: minutes, caloriesBurned: 300, intensity: .medium)
}

let goals = User.Goals(dailyCalories: 2000, dailyProtein: 150, weeklyWorkouts: 4)

struct DayKeyTests {
    @Test func usesTheLocalDay() {
        // 11:30pm in New York is already the next day in UTC.
        #expect(DayKey(date("2026-10-28T03:30:00.000Z"), calendar: newYork).rawValue == "2026-10-27")
    }

    @Test func storesLogsAtLocalNoon() {
        let key = DayKey(rawValue: "2026-11-01")!
        // The day daylight saving ends: noon is 17:00 UTC (EST).
        #expect(key.storedDate(calendar: newYork) == date("2026-11-01T17:00:00.000Z"))
        #expect(key.adding(days: -1, calendar: newYork).rawValue == "2026-10-31")
    }

    @Test func rejectsAnythingButADate() {
        #expect(DayKey(rawValue: "2026-1-1") == nil)
        #expect(DayKey(rawValue: "today") == nil)
    }
}

struct DaySummaryTests {
    let now = date("2026-10-27T18:00:00.000Z")

    @Test func sumsTodaysMealsOnly() {
        let summary = DaySummary(
            meals: [meal("2026-10-27T16:00:00.000Z", calories: 600, protein: 40),
                    meal("2026-10-27T12:00:00.000Z", calories: 300.5, protein: 20),
                    meal("2026-10-26T16:00:00.000Z", calories: 900)],
            workouts: [], checkIns: [], goals: goals, now: now, calendar: newYork
        )
        #expect(summary.calories == 900.5)
        #expect(summary.protein == 60)
        #expect(summary.meals.count == 2)
        #expect(summary.meals.first?.calories == 600, "Newest first")
    }

    @Test func countsSessionsOverTheLastSevenDays() {
        let summary = DaySummary(
            meals: [],
            workouts: [workout("2026-10-27T12:00:00.000Z"), workout("2026-10-21T19:00:00.000Z"), workout("2026-10-20T17:00:00.000Z")],
            checkIns: [], goals: goals, now: now, calendar: newYork
        )
        #expect(summary.weeklyWorkouts == 2)
    }

    @Test func theNextStepIsCheckInThenMealThenWorkoutThenMeals() {
        let today = DayKey(now, calendar: newYork)
        let checkIn = CheckIn.starting(on: today)
        let breakfast = meal("2026-10-27T16:00:00.000Z")
        #expect(DaySummary(meals: [], workouts: [], checkIns: [], goals: goals, now: now, calendar: newYork).nextStep == .checkIn)
        #expect(DaySummary(meals: [], workouts: [], checkIns: [checkIn], goals: goals, now: now, calendar: newYork).nextStep == .meal)
        let fed = DaySummary(meals: [breakfast], workouts: [], checkIns: [checkIn], goals: goals, now: now, calendar: newYork)
        // A workout next, unless the verdict says recover.
        #expect(fed.nextStep == (fed.readiness.level == .low ? .meal : .workout))
        // Trained today: back to meals for the rest of the day.
        #expect(DaySummary(meals: [breakfast], workouts: [workout("2026-10-27T12:00:00.000Z")], checkIns: [checkIn],
                           goals: goals, now: now, calendar: newYork).nextStep == .meal)
    }

    @Test func yesterdaysCheckInIsNotToday() {
        let yesterday = CheckIn.starting(on: DayKey(rawValue: "2026-10-26")!)
        let summary = DaySummary(meals: [], workouts: [], checkIns: [yesterday], goals: goals, now: now, calendar: newYork)
        #expect(summary.checkIn == nil)
        #expect(summary.readiness.factors.bodyScore == nil)
    }

    @Test func theStreakForgivesOneMissedDay() {
        let today = DayKey(rawValue: "2026-10-27")!
        func streak(_ days: [String]) -> Int {
            Rhythm(meals: days.map { meal("\($0)T16:00:00.000Z") }, workouts: [], checkIns: [], today: today, calendar: newYork).current
        }
        #expect(streak(["2026-10-27", "2026-10-26", "2026-10-25"]) == 3)
        #expect(streak(["2026-10-27", "2026-10-25", "2026-10-24"]) == 3, "One gap is a grace day")
        #expect(streak(["2026-10-27", "2026-10-24"]) == 1, "Two missed days end it")
        #expect(streak(["2026-10-26", "2026-10-25"]) == 2, "Today doesn't break it before it's over")
        #expect(streak([]) == 0)
    }

    @Test func theStreakCountsCheckIns() {
        let today = DayKey(rawValue: "2026-10-27")!
        let streak = Rhythm(
            meals: [meal("2026-10-26T16:00:00.000Z")], workouts: [],
            checkIns: [CheckIn.starting(on: today)], today: today, calendar: newYork
        ).current
        #expect(streak == 2)
    }

    @Test func anEmptyHistoryReadsLow() {
        let summary = DaySummary(meals: [], workouts: [], checkIns: [], goals: goals, now: now, calendar: newYork)
        #expect(summary.readiness.level == .low)
    }
}

/// The store against a fake API: what reaches the server, and what Today shows afterwards.
struct TodayStoreTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "TodayStoreTests.\(UUID().uuidString)")!

    func signedIn(_ server: StubServer) throws -> SessionStore {
        try vault.write(JSONEncoder().encode(Session(token: token(expiringAt: .now.addingTimeInterval(3600)), user: sam)))
        return SessionStore(api: server.client, vault: vault, defaults: defaults)
    }

    nonisolated static let mealJSON = #"{"_id":"m1","user":"u1","date":"2026-10-27T16:00:00.000Z","mealType":"Lunch","foodName":"Rice bowl","calories":640,"protein":38.5,"carbs":80,"fats":14,"createdAt":"2026-10-27T16:01:02.345Z","__v":0}"#
    nonisolated static let workoutJSON = #"{"_id":"w1","user":"u1","date":"2026-10-27T16:00:00.000Z","type":"Cardio","workoutName":"Run","duration":30,"caloriesBurned":300,"intensity":"High","__v":0}"#
    nonisolated static let checkInJSON = #"{"_id":"c1","user":"u1","dayKey":"2026-10-27","sleepHours":7.5,"energy":4,"soreness":2,"waterCups":3}"#

    @Test func loadsAllThreeLogsWithTheToken() async throws {
        let server = StubServer { request in
            #expect(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
            switch request.url?.path() {
            case "/api/diets": return (200, Data("[\(Self.mealJSON)]".utf8))
            case "/api/workouts": return (200, Data("[\(Self.workoutJSON)]".utf8))
            case "/api/checkins": return (200, Data("[\(Self.checkInJSON)]".utf8))
            default: return (404, Data())
            }
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let store = TodayStore(session: session)

        await store.load()

        #expect(store.phase == .loaded)
        #expect(store.meals.first?.foodName == "Rice bowl")
        #expect(store.meals.first?.protein == 38.5)
        #expect(store.workouts.first?.intensity == .high)
        #expect(store.checkIns.first?.dayKey.rawValue == "2026-10-27")
    }

    @Test func anExpiredSessionWhileLoadingSignsOut() async throws {
        let server = StubServer(status: 401, json: #"{"message":"Not authorized, token failed"}"#)
        let session = try signedIn(server)
        defer { vault.delete() }

        await TodayStore(session: session).load()

        #expect(session.user == nil)
        #expect(session.sessionEnded)
        #expect(vault.read() == nil)
    }

    @Test func aServerErrorOnFirstLoadShowsTheMessage() async throws {
        let server = StubServer(status: 500, json: #"{"message":"Server error"}"#)
        let session = try signedIn(server)
        defer { vault.delete() }
        let store = TodayStore(session: session)

        await store.load()

        #expect(store.phase == .failed("Server error"))
        #expect(session.user != nil, "Only a 401 ends the session")
    }

    @Test func loggingAMealSendsItAndAddsWhatTheServerSaved() async throws {
        let server = StubServer(status: 201, json: Self.mealJSON)
        let session = try signedIn(server)
        defer { vault.delete() }
        let store = TodayStore(session: session)
        let noon = DayKey(rawValue: "2026-10-27")!.storedDate(calendar: newYork)

        try await store.log(NewMeal(date: noon, mealType: .lunch, foodName: "Rice bowl", calories: 640, protein: 38.5, carbs: 80, fats: 14))

        #expect(store.meals.map(\.id) == ["m1"])
        let request = try #require(server.lastRequest)
        #expect(request.httpMethod == "POST")
        let body = try JSONSerialization.jsonObject(with: try #require(request.httpBody)) as? [String: Any]
        #expect(body?["date"] as? String == "2026-10-27T16:00:00.000Z")
        #expect(body?["mealType"] as? String == "Lunch")
        #expect(body?["protein"] as? Double == 38.5)
    }

    @Test func savingACheckInReplacesThatDay() async throws {
        let server = StubServer(status: 200, json: Self.checkInJSON)
        let session = try signedIn(server)
        defer { vault.delete() }
        let store = TodayStore(session: session)
        let day = DayKey(rawValue: "2026-10-27")!

        try await store.save(CheckIn(dayKey: day, sleepHours: 7.5, energy: 4, soreness: 2, waterCups: 3))
        try await store.save(CheckIn(dayKey: day, sleepHours: 7.5, energy: 4, soreness: 2, waterCups: 3))

        #expect(store.checkIns.count == 1)
        #expect(server.lastRequest?.httpMethod == "PUT")
        #expect(server.lastRequest?.url?.path() == "/api/checkins/2026-10-27")
        let body = try server.lastBodyObject()
        #expect(body["dayKey"] == nil, "The day goes in the URL")
        #expect(body["sleepHours"] as? Double == 7.5)
    }

    @Test func aRefusedDeletePutsTheMealBack() async throws {
        let server = StubServer { request in
            request.httpMethod == "GET"
                ? (200, Data(request.url?.path() == "/api/diets" ? "[\(Self.mealJSON)]".utf8 : "[]".utf8))
                : (500, Data(#"{"message":"Server error"}"#.utf8))
        }
        let session = try signedIn(server)
        defer { vault.delete() }
        let store = TodayStore(session: session)
        await store.load()
        let meal = try #require(store.meals.first)

        await #expect(throws: APIError.self) { try await store.delete(meal) }

        #expect(store.meals == [meal])
    }

    @Test func newGoalsReachTheSession() async throws {
        let updated = #"{"message":"Goals updated","user":{"_id":"u1","username":"Sam","email":"sam@example.com","goals":{"dailyCalories":2400,"dailyProtein":160,"weeklyWorkouts":5}}}"#
        let server = StubServer(status: 200, json: updated)
        let session = try signedIn(server)
        defer { vault.delete() }

        try await TodayStore(session: session).updateGoals(.init(dailyCalories: 2400, dailyProtein: 160, weeklyWorkouts: 5))

        #expect(session.user?.goals.dailyCalories == 2400)
        let saved = try JSONDecoder().decode(Session.self, from: try #require(vault.read()))
        #expect(saved.user.goals.weeklyWorkouts == 5, "Kept for the next launch")
    }
}

struct SearchDecodingTests {
    @Test func readsFoodsAndTheFallbackNote() async throws {
        let json = #"{"foods":[{"fdcId":1,"description":"GREEK YOGURT, PLAIN","brandOwner":"Fage","dataType":"Branded","nutrition":{"calories":100,"protein":18,"carbs":6,"fats":0.5,"fiber":0,"sugar":5,"sodium":65},"servingSize":170,"servingSizeUnit":"g","matchScore":40}],"totalResults":1,"message":"Showing fallback suggestions."}"#
        let results = try await StubServer(status: 200, json: json).client.searchFoods("yogurt")

        #expect(results.items.first?.displayName == "Greek Yogurt, Plain")
        #expect(results.items.first?.nutrition.protein == 18)
        #expect(results.message == "Showing fallback suggestions.")
    }

    @Test func readsExercises() async throws {
        let json = #"{"workouts":[{"id":"barbell-squat-0","name":"Barbell Squat","type":"Strength","equipment":"barbell","target":"quadriceps","caloriesPerMinute":8,"intensity":"High","instructions":[]}],"totalResults":1}"#
        let results = try await StubServer(status: 200, json: json).client.searchExercises("squat")

        #expect(results.items.first?.type == .strength)
        #expect(results.items.first?.caloriesPerMinute == 8)
        #expect(results.message == nil)
    }
}

struct GreetingTests {
    @Test func saysTheTimeOfDayAndTheFirstName() {
        #expect(Greeting.text(hour: 7, name: "alex perez") == "Good morning, Alex")
        #expect(Greeting.text(hour: 12, name: "Sam") == "Good afternoon, Sam")
        #expect(Greeting.text(hour: 17, name: "Sam") == "Good evening, Sam")
        #expect(Greeting.text(hour: 2, name: "Sam") == "Good evening, Sam", "Late at night is still evening")
        #expect(Greeting.text(hour: 9, name: "") == "Good morning")
        #expect(Greeting.text(hour: 9, name: "sam@example.com") == "Good morning", "Not an email address")
    }
}
