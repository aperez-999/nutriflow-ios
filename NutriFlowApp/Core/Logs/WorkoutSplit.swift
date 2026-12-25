import Foundation

/// The kind of day a workout was in a split (Push, Pull, Legs, Upper, …), read from its name.
enum SplitDay: String, CaseIterable {
    case push = "Push", pull = "Pull", legs = "Legs", upper = "Upper", lower = "Lower"
    case fullBody = "Full body", chestBack = "Chest & back", shouldersArms = "Shoulders & arms"
    case chest = "Chest", back = "Back", shoulders = "Shoulders", arms = "Arms", core = "Core"
    case cardio = "Cardio"

    /// Nil when the name says nothing about it (a run is still cardio, from its type).
    init?(_ workout: Workout) {
        self.init(name: workout.workoutName, type: workout.type)
    }

    /// From what a session is called, such as "Push day" or "legs".
    init?(name: String?, type: Workout.Kind = .strength) {
        let name = (name ?? "").lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        switch true {
        case has("full body", "full-body", "total body", "whole body"): self = .fullBody
        case has("push"): self = .push
        case has("pull"): self = .pull
        case has("upper"): self = .upper
        case has("lower"): self = .lower
        case has("chest") && has("back"): self = .chestBack
        case has("shoulder", "delt") && has("arm", "bicep", "tricep"): self = .shouldersArms
        case has("leg", "squat", "glute", "quad", "hamstring"): self = .legs
        case has("chest", "bench"): self = .chest
        case has("back", "deadlift", "row"): self = .back
        case has("shoulder", "delt", "overhead press"): self = .shoulders
        case has("arm", "bicep", "tricep", "curl"): self = .arms
        case has("core", "abs"): self = .core
        default:
            guard type == .cardio else { return nil }
            self = .cardio
        }
    }
}

extension SplitDay {
    /// As the day's plan says it: "Upper body", "Pull".
    var planTitle: String {
        switch self {
        case .upper: "Upper body"
        case .lower: "Lower body"
        case .chestBack: "Chest and back"
        case .shouldersArms: "Shoulders and arms"
        default: rawValue
        }
    }

    /// What a day of this kind works, in the check-in's areas, so a sore one can be left alone.
    var areas: Set<BodyArea> {
        switch self {
        case .push: [.chest, .shoulders, .arms]
        case .pull: [.back, .arms]
        case .legs, .lower: [.legs]
        case .upper: BodyArea.upper
        case .fullBody: Set(BodyArea.allCases)
        case .chestBack: [.chest, .back]
        case .shouldersArms: [.shoulders, .arms]
        case .chest: [.chest]
        case .back: [.back]
        case .shoulders: [.shoulders]
        case .arms: [.arms]
        case .core: [.core]
        case .cardio: []
        }
    }
}

/// The program a run of workouts follows, when it follows one: Push / Pull / Legs, Upper /
/// Lower, the Arnold split, a body-part split, or full body.
enum SplitProgram: String {
    case ppl = "Push / Pull / Legs"
    case upperLower = "Upper / Lower"
    case arnold = "Arnold split"
    case bodyPart = "Body-part split"
    case fullBody = "Full body"

    /// From the days of the last two weeks; nil when they don't add up to one.
    init?(days: [SplitDay]) {
        let seen = Set(days)
        let count = { (day: SplitDay) in days.filter { $0 == day }.count }
        if seen.isSuperset(of: [.push, .pull, .legs]) { self = .ppl }
        else if seen.isSuperset(of: [.chestBack, .shouldersArms]) { self = .arnold }
        else if seen.isSuperset(of: [.upper, .lower]) || seen.isSuperset(of: [.upper, .legs]) { self = .upperLower }
        else if seen.intersection([.chest, .back, .shoulders, .arms]).count >= 3 { self = .bodyPart }
        else if count(.fullBody) >= 2 { self = .fullBody }
        else { return nil }
    }

    /// Its days in order, the way the plan goes round them.
    var days: [SplitDay] {
        switch self {
        case .ppl: [.push, .pull, .legs]
        case .upperLower: [.upper, .lower]
        case .arnold: [.chestBack, .shouldersArms, .legs]
        case .bodyPart: [.chest, .back, .legs, .shoulders, .arms]
        case .fullBody: [.fullBody]
        }
    }
}
