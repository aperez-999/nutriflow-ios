import Foundation
import Testing
@testable import NutriFlowApp

/// Logging a workout set by set: what a named session brings back, what's new, how it
/// compares with last time, and what it burned.
struct WorkoutSessionTests {
    let now = Date(timeIntervalSince1970: 1_797_000_000)

    func exercise(_ name: String, primary: [String]) -> LibraryExercise {
        LibraryExercise(slug: name.lowercased().replacingOccurrences(of: " ", with: "-"), name: name, muscleGroup: "Group",
                        equipment: "Dumbbells", difficulty: "beginner", primary: primary, secondary: [], summary: "", cues: [],
                        videoUrl: nil)
    }

    var library: [LibraryExercise] {
        [exercise("Bench Press", primary: ["chest"]), exercise("Dumbbell Fly", primary: ["chest"]),
         exercise("Shoulder Press", primary: ["shoulders"]), exercise("Lateral Raise", primary: ["shoulders"]),
         exercise("Triceps Pushdown", primary: ["triceps"]), exercise("Pull-ups", primary: ["lats"]),
         exercise("Squats", primary: ["quads", "glutes"])]
    }

    func session(_ name: String, daysAgo: Double, _ exercises: [Workout.Exercise]) -> Workout {
        Workout(id: "\(name)-\(daysAgo)", date: now.addingTimeInterval(-daysAgo * 86_400), type: .strength,
                workoutName: name, duration: 60, caloriesBurned: 250, exercises: exercises)
    }

    let bench = Workout.Exercise(name: "Bench Press", slug: "bench-press",
                                 sets: [.init(weightKg: 60, reps: 8), .init(weightKg: 60, reps: 8), .init(weightKg: 60, reps: 6)])

    @Test func pushDayBringsBackTheLastOneAndAddsTwoNew() {
        let history = [session("Push day", daysAgo: 4, [bench]), session("Legs", daysAgo: 2, [])]
        let plan = WorkoutPlanner.plan(named: "push", history: history, library: library, now: now)
        #expect(plan.first?.exercise == bench, "the last push day comes back with its weights")
        #expect(!plan[0].isNew)
        let added = plan.dropFirst()
        #expect(added.count == WorkoutPlanner.newPerSession)
        #expect(added.allSatisfy { $0.isNew })
        #expect(added.allSatisfy { !["Pull-ups", "Squats", "Bench Press"].contains($0.exercise.name) }, "only push muscles, nothing twice")
        #expect(Set(added.map(\.exercise.name)).contains { $0.contains("Shoulder") || $0.contains("Lateral") || $0.contains("Triceps") },
                "a muscle the plan doesn't cover yet comes first")
    }

    @Test func aFirstSessionStartsWithAFewForEachMuscle() {
        let plan = WorkoutPlanner.plan(named: "Push day", history: [], library: library, now: now)
        #expect(plan.count == 5)
        #expect(plan.allSatisfy { !$0.isNew }, "nothing is 'new' when there's nothing to compare with")
        let muscles = Set(plan.compactMap { suggestion in library.first { $0.name == suggestion.exercise.name }?.primary.first })
        #expect(muscles == ["chest", "shoulders", "triceps"])
    }

    @Test func aNameThatSaysNothingStartsEmpty() {
        #expect(WorkoutPlanner.plan(named: "Tuesday", history: [], library: library, now: now).isEmpty)
    }

    @Test func lastTimeIsTheMostRecent() {
        let heavier = Workout.Exercise(name: "Bench Press", sets: [.init(weightKg: 65, reps: 5)])
        let history = [session("Push", daysAgo: 10, [bench]), session("Upper", daysAgo: 3, [heavier])]
        #expect(WorkoutPlanner.lastTime("bench press", in: history, before: now) == heavier)
        #expect(WorkoutPlanner.lastTime("Bench Press", in: history, before: now.addingTimeInterval(-5 * 86_400)) == bench)
    }

    @Test func progressSaysWhatMoved() {
        let more = Workout.Exercise(name: "Bench Press", sets: [.init(weightKg: 62.5, reps: 8)])
        #expect(WorkoutProgress.change(more, since: bench, us: false) == "2.5 kg more than last time")
        let reps = Workout.Exercise(name: "Bench Press", sets: [.init(weightKg: 60, reps: 10)])
        #expect(WorkoutProgress.change(reps, since: bench, us: false) == "2 more reps than last time")
        #expect(WorkoutProgress.change(bench, since: bench, us: false) == nil)
        #expect(WorkoutProgress.change(bench, since: nil, us: false) == nil)
    }

    @Test func caloriesComeFromTheWorkDone() {
        // 80 kg, an hour, 20 sets: MET 4, three above rest, 240 kcal.
        let estimate = WorkoutCalories.session(minutes: 60, sets: 20, kg: 80)
        #expect(estimate.kcal == 240)
        #expect(estimate.low < estimate.kcal && estimate.kcal < estimate.high)
        // The same hour with twice the work burns more, and never past MET 6.
        #expect(WorkoutCalories.session(minutes: 60, sets: 40, kg: 80).kcal > estimate.kcal)
        #expect(WorkoutCalories.session(minutes: 60, sets: 200, kg: 80).kcal == 400)
    }

    @Test func aSessionSavesOnlyWhatWasDoneInKilograms() {
        var draft = SessionDraft.live(now: now)
        draft.exercises = [SessionDraft.exercise(bench, isNew: false, last: nil, us: true)]
        #expect(draft.exercises[0].sets[0].weight == 132.5, "60 kg shows as pounds, to the half")
        #expect(draft.saved(us: true).isEmpty, "nothing ticked off yet")
        draft.exercises[0].sets[0].isDone = true
        let saved = draft.saved(us: true)
        #expect(saved.count == 1 && saved[0].sets.count == 1)
        #expect(abs((saved[0].sets[0].weightKg ?? 0) - 60.1) < 0.05)
        #expect(draft.setCount == 1)
    }

    @Test func holdsAreTimed() {
        let plank = SessionDraft.exercise(Workout.Exercise(name: "Plank", sets: [.init(seconds: 45)]), isNew: false, last: nil, us: false)
        #expect(plank.isTimed)
        var draft = SessionDraft.after(now: now)
        draft.exercises = [plank]
        #expect(draft.saved(us: false).first?.sets.first == Workout.Exercise.Set(seconds: 45))
    }
}
