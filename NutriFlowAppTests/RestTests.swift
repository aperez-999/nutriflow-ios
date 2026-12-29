import Foundation
import Testing
@testable import NutriFlowApp

/// The rest between sets: how long it suggests and why, your own changes, and coming back to it.
@MainActor
struct RestTests {
    let defaults = UserDefaults(suiteName: "RestTests.\(UUID().uuidString)")!
    let now = Date(timeIntervalSince1970: 1_798_000_000)

    private func clock(at date: Date? = nil) -> RestClock { RestClock(defaults: defaults, center: nil, now: date ?? now) }

    @Test(arguments: [
        ("Squats", 5.0, 180), ("Bench Press", 3, 180), ("Squats", 8, 150), ("Romanian Deadlift", 15, 120),
        ("Bench Press", 8, 120), ("Pull-ups", 10, 120), ("Push-ups", 20, 90),
        ("Bicep Curl", 10, 90), ("Lateral Raise", 15, 60), ("Leg extension", 12, 90),
        ("Plank", 0, 60), ("Hanging leg raise", 12, 60),
    ]) func theLiftAndItsRepsDecide(name: String, reps: Double, seconds: Int) {
        #expect(RestAdvice.after(name, reps: reps, day: "Push").seconds == seconds)
    }

    @Test func theDayDecidesWhenTheNameSaysNothing() {
        #expect(RestAdvice.after("Sissy thing", reps: 10, day: "Leg day") == RestAdvice(seconds: 120, reason: "For a leg day"))
        #expect(RestAdvice.after(nil, reps: nil, day: "Core").seconds == 60)
        #expect(RestAdvice.after(nil, reps: nil, day: "Tuesday").seconds == 90)
    }

    @Test func aChangeIsKeptForThatExercise() {
        let clock = clock()
        let bench = RestAdvice.after("Bench Press", reps: 8, day: "Push")
        clock.start(bench, exercise: "Bench Press", now: now)
        clock.change(by: 15, now: now)
        clock.change(by: 15, now: now)
        #expect(clock.current?.ends == now.addingTimeInterval(150))
        clock.start(bench, exercise: "bench press", now: now)
        #expect(clock.current?.length == 150)
        #expect(clock.current?.reason == "Your usual for this")
        clock.start(.after("Bicep Curl", reps: 10, day: "Pull"), exercise: "Bicep Curl", now: now)
        #expect(clock.current?.length == 90, "Only for the one that was changed")
        // Back to what's suggested: nothing of yours to keep.
        clock.start(bench, exercise: "Bench Press", now: now)
        clock.change(by: -30, now: now)
        clock.start(bench, exercise: "Bench Press", now: now)
        #expect(clock.current?.reason == bench.reason)
    }

    @Test func itStaysWithinReason() {
        let clock = clock()
        clock.start(RestAdvice(seconds: 30, reason: ""), exercise: nil, now: now)
        for _ in 0..<5 { clock.change(by: -15, now: now) }
        #expect(clock.current?.length == 15)
        for _ in 0..<60 { clock.change(by: 15, now: now) }
        #expect(clock.current?.length == 600)
    }

    @Test func itCarriesOnAfterTheAppIsClosed() {
        clock().start(RestAdvice(seconds: 90, reason: ""), exercise: "Squats", now: now)
        #expect(clock(at: now.addingTimeInterval(60)).current?.ends == now.addingTimeInterval(90))
        #expect(clock(at: now.addingTimeInterval(3600)).current == nil, "Not one from an earlier workout")
        let again = clock(at: now)
        again.stop()
        #expect(clock(at: now).current == nil)
    }

    @Test func theNextSetIsNamed() {
        var draft = SessionDraft.live(now: now)
        draft.exercises = ["Bench Press", "Dips"].map { .init(name: $0, isTimed: false, sets: [.init(), .init()]) }
        let bench = draft.exercises[0].id
        draft.exercises[0].sets[0].isDone = true
        #expect(draft.nextSet(after: bench) == "Bench Press, set 2")
        draft.exercises[0].sets[1].isDone = true
        #expect(draft.nextSet(after: bench) == "Dips, set 1")
        draft.exercises[1].sets[0].isDone = true
        draft.exercises[1].sets[1].isDone = true
        #expect(draft.nextSet(after: bench) == nil)
    }

    @Test func aPageBeingWrittenIsKeptForTheDay() {
        let today = DayKey(now)
        NotebookSheet.keep("Push\nBench 135 x 8", day: today, defaults: defaults)
        #expect(NotebookSheet.unsaved(day: today, defaults: defaults) == "Push\nBench 135 x 8")
        #expect(NotebookSheet.unsaved(day: today.adding(days: 1), defaults: defaults).isEmpty)
        NotebookSheet.keep("", day: today, defaults: defaults)
        #expect(NotebookSheet.unsaved(day: today, defaults: defaults).isEmpty)
    }
}
