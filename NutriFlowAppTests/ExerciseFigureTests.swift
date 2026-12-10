import CoreGraphics
import Testing
@testable import NutriFlowApp

struct ExerciseFigureTests {
    private func exercise(_ name: String, group: String = "Full Body") -> LibraryExercise {
        LibraryExercise(slug: name, name: name, muscleGroup: group, equipment: "", difficulty: "", primary: [], secondary: [],
                        summary: "", cues: [], videoUrl: nil)
    }

    @Test func eachExerciseGetsItsOwnMovement() {
        #expect(Movement.of(exercise("Pull-ups")).anchor == .hands)
        #expect(Movement.of(exercise("Rowing Machine")).anchor == .hips, "\"machine\" has \"chin\" in it, and isn't a chin-up")
        #expect(Movement.of(exercise("Lat Pulldown")).anchor == .hips)
        #expect(Movement.of(exercise("Squats")).anchor == .feet)
    }

    @Test func whatHoldsStillStaysPut() {
        for name in ["Squats", "Pull-ups", "Seated Cable Row", "Walking Lunge", "Bench Press"] {
            let movement = Movement.of(exercise(name))
            let fixed: (Joints) -> CGPoint = switch movement.anchor {
            case .feet: \.foot
            case .hands: \.hand
            case .hips: \.hip
            }
            for t in [0.0, 0.3, 1] {
                let point = fixed(movement.joints(at: t))
                #expect(abs(point.x) < 0.001 && abs(point.y) < 0.001, "\(name) at \(t)")
            }
        }
    }

    @Test func calfRaiseRises() {
        let raise = Movement.of(exercise("Standing Calf Raise"))
        #expect(raise.joints(at: 1).hip.y == raise.joints(at: 0).hip.y - 10)
    }
}
