import Foundation
import Testing
@testable import NutriFlowApp

/// A workout written like a notebook page reads as exercises and sets.
struct NotebookTests {
    let lb = 0.45359237

    func kg(_ pounds: Double) -> Double { pounds * lb }

    func near(_ a: Double?, _ b: Double) -> Bool { abs((a ?? -1) - b) < 0.3 }

    @Test func aWholePage() {
        let page = Notebook.read("""
        Push
        Bench 135 x 8, 8, 6
        Incline DB 50 x 10, 10, 8
        Dips bw x 12, 10
        Plank 3 x 45s
        60 min
        """, us: true, known: ["Bench Press", "Incline Dumbbell Press", "Dips", "Plank"])
        #expect(page.title == "Push")
        #expect(page.minutes == 60)
        #expect(page.unread.isEmpty)
        let names = page.exercises.map(\.name)
        #expect(names == ["Bench Press", "Incline Dumbbell Press", "Dips", "Plank"])
        let bench = page.exercises[0]
        #expect(bench.sets.map(\.reps) == [8, 8, 6])
        #expect(bench.sets.allSatisfy { near($0.weightKg, kg(135)) })
        #expect(page.exercises[2].sets == [.init(reps: 12), .init(reps: 10)])
        #expect(page.exercises[3].sets == Array(repeating: .init(seconds: 45), count: 3))
        #expect(page.setCount == 11)
    }

    @Test func setsTimesReps() {
        let squat = Notebook.exercise("Squat 3x5 @ 100kg", us: true)
        #expect(squat?.sets.count == 3)
        #expect(squat?.sets.allSatisfy { $0.reps == 5 && near($0.weightKg, 100) } == true)
        let trailing = Notebook.exercise("Row 4 x 10 60", us: false)
        #expect(trailing?.sets.count == 4 && near(trailing?.sets.first?.weightKg, 60))
        let pullups = Notebook.exercise("Pullups 3x10", us: false)
        #expect(pullups?.name == "Pull-ups")
        #expect(pullups?.sets == Array(repeating: .init(reps: 10), count: 3))
    }

    @Test func weightsThatChange() {
        let deadlift = Notebook.exercise("deadlift 225x5, 245x3, 3", us: true)
        #expect(deadlift?.name == "Deadlift")
        #expect(deadlift?.sets.map(\.reps) == [5, 3, 3])
        #expect(near(deadlift?.sets[0].weightKg, kg(225)) && near(deadlift?.sets[2].weightKg, kg(245)))
        let metric = Notebook.exercise("Bench 60 kg × 8, 8", us: true)
        #expect(near(metric?.sets[1].weightKg, 60), "a unit written wins over the setting")
    }

    @Test func cardio() {
        let run = Notebook.exercise("Run 5 km 28 min", us: false)
        #expect(run?.sets == [.init(seconds: 1680)])
        let page = Notebook.read("Bike 20 min\nRun 1h", us: false)
        #expect(page.title == nil)
        #expect(page.isCardio)
        #expect(page.duration == 80)
        #expect(Notebook.met(for: "Treadmill run") == 9.8)
    }

    @Test func linesItCantReadAreKept() {
        let page = Notebook.read("Legs\nsquats felt heavy today\nLeg press 3x12 @ 200", us: true)
        #expect(page.unread == ["squats felt heavy today"])
        #expect(page.exercises.count == 1)
        #expect(page.duration == 10, "three sets, rounded to five minutes")
    }

    @Test func writtenBackTheSameWay() {
        let exercises = [
            Workout.Exercise(name: "Bench Press", sets: [.init(weightKg: kg(135), reps: 8), .init(weightKg: kg(135), reps: 8),
                                                         .init(weightKg: kg(145), reps: 5)]),
            Workout.Exercise(name: "Dips", sets: [.init(reps: 12)]),
            Workout.Exercise(name: "Plank", sets: [.init(seconds: 45), .init(seconds: 45)]),
            Workout.Exercise(name: "Bike", sets: [.init(seconds: 900)]),
        ]
        let text = Notebook.text(name: "Push", exercises: exercises, us: true)
        #expect(text == "Push\nBench Press 135 x 8, 8, 145 x 5\nDips bw x 12\nPlank 2 x 45s\nBike 15 min")
        let again = Notebook.read(text, us: true, known: ["Bench Press", "Dips", "Plank", "Bike"])
        #expect(again.exercises.map(\.sets.count) == [3, 1, 2, 1])
        #expect(again.unread.isEmpty)
    }

    @Test func aTitleWithANumber() {
        let page = Notebook.read("Week 2 legs\nSquat 3x5 @ 100", us: false)
        #expect(page.title == "Week 2 legs")
        #expect(page.exercises.count == 1 && page.unread.isEmpty)
    }
}
