import Foundation
import Testing
@testable import NutriFlowApp

struct NotebookEntryTests {
    let morning = date("2026-10-26T15:00:00.000Z")

    /// The entry for a workout opened to edit, with `text` in place of the page when given.
    func entry(editing workout: Workout, text: String? = nil) -> NotebookEntry {
        let page = Notebook.read(text ?? Notebook.text(editing: workout, us: true), us: true)
        return NotebookEntry(page: page, editing: workout, kg: 80)
    }

    func run(source: Workout.CalorieSource? = nil) -> Workout {
        Workout(id: "w", date: morning, type: .cardio, workoutName: "Treadmill", duration: 30, caloriesBurned: 210,
                intensity: .high, speedKmh: 6, calorieSource: source)
    }

    @Test func aWorkoutWithoutSetsOpensWithItsNameAndTime() {
        #expect(Notebook.text(editing: run(), us: true) == "Treadmill\n30 min")
        let entry = entry(editing: run())
        #expect(entry.isQuickLog && entry.canSave)
        #expect(entry.summary == "30 min, 210 kcal")
        // Saved as it opened, nothing about it changes: not its kind, effort or speed.
        let saved = entry.change(on: morning).applied(to: run())
        #expect(saved == run())
    }

    @Test func itsCaloriesMoveWithTheTimeUntilTheyAreWritten() {
        #expect(entry(editing: run(), text: "Treadmill\n60 min").calories.kcal == 420)
        let written = entry(editing: run(), text: "Hill walk\n30 min\n1,250 kcal")
        #expect(written.calories.kcal == 1250 && written.calories.source == .manual)
        #expect(written.change(on: morning).workoutName == "Hill walk")
    }

    @Test func aWatchNumberSurvivesAnEdit() {
        let lifted = Workout(id: "w", date: morning, type: .strength, workoutName: "Push", duration: 72, caloriesBurned: 410,
                             exercises: [.init(name: "Bench Press", sets: [.init(weightKg: 60, reps: 8), .init(weightKg: 60, reps: 8)])],
                             calorieSource: .watch)
        #expect(Notebook.text(editing: lifted, us: false).hasSuffix("72 min"), "Two sets alone would read as five minutes")
        let change = entry(editing: lifted).change(on: morning)
        #expect(change.duration == 72 && change.caloriesBurned == 410 && change.calorieSource == .watch)
    }

    @Test func setsWrittenOntoAQuickLogAreEstimated() {
        let quick = Workout(id: "w", date: morning, type: .strength, workoutName: "Push day", duration: 45, caloriesBurned: 999)
        let entry = entry(editing: quick, text: "Push day\n45 min\nBench 135 x 8, 8, 8")
        #expect(entry.calories.source == .estimate && entry.calories.kcal < 400)
        #expect(entry.change(on: morning).exercises?.count == 1)
    }

    @Test func theDayIsSentOnlyWhenItMoved() {
        let entry = entry(editing: run())
        #expect(entry.change(on: morning).date == nil)
        let dayBefore = morning.addingTimeInterval(-86_400)
        #expect(entry.change(on: dayBefore).date == dayBefore)
    }

    @Test func aNewPageNeedsSomethingDone() {
        #expect(!NotebookEntry(page: Notebook.read("Push\n45 min", us: true)).canSave)
        let entry = NotebookEntry(page: Notebook.read("Bike 30 min", us: true), kg: 80)
        #expect(entry.canSave && entry.minutes == 30 && entry.summary.contains("about"))
        #expect(entry.change(on: morning).type == .cardio)
    }

    @Test func aLineOfCaloriesIsNotAnExercise() {
        #expect(Notebook.caloriesOnly("burned 300 calories") == 300)
        #expect(Notebook.caloriesOnly("Bike 15 min") == nil)
        #expect(Notebook.caloriesOnly("135 x 8") == nil)
    }

    @Test func anEditWhileWaitingToSendKeepsItsSets() throws {
        let id = Outbox.newID()
        var outbox = Outbox(items: [.workout(id: id, NewWorkout(date: morning, type: .strength, workoutName: "Push", duration: 30,
                                                                caloriesBurned: 100, intensity: .medium))])
        var edited = try #require(outbox.items.first?.shownWorkout)
        edited.exercises = [.init(name: "Bench Press", sets: [.init(weightKg: 60, reps: 8)])]
        outbox.update(id, to: edited)
        #expect(outbox.items.first?.shownWorkout?.exercises == edited.exercises)
    }
}
