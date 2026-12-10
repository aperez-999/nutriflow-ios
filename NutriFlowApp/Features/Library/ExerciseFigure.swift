import SwiftUI

/// The form of an exercise as a side-on figure moving between the start and the end of one rep,
/// drawn like the body map: limbs in the body's color, the worked ones in Train's. With Reduce
/// Motion on it holds still, the start faint behind the end.
struct ExerciseFigure: View {
    let exercise: LibraryExercise
    var height: CGFloat = 170

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var movement: Movement { Movement.of(exercise) }

    var body: some View {
        let movement = movement
        let shades = Shades(primary: exercise.primary, secondary: exercise.secondary)
        Group {
            if reduceMotion {
                Canvas { context, size in
                    FigureDrawing(movement: movement, shades: shades, size: size).draw(in: &context, at: 0, faint: true)
                    FigureDrawing(movement: movement, shades: shades, size: size).draw(in: &context, at: 1)
                }
            } else {
                TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                    // Down and up again every 2.6 s, easing at both ends as a rep does.
                    let seconds = timeline.date.timeIntervalSinceReferenceDate
                    let phase = (1 - cos(seconds * 2 * .pi / 2.6)) / 2
                    Canvas { context, size in
                        FigureDrawing(movement: movement, shades: shades, size: size).draw(in: &context, at: phase)
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel("Drawing of \(exercise.name.lowercased()), from the start of a rep to the end")
    }
}

// MARK: The body

/// Where the figure is in a rep. Angles in degrees. A limb's angle is from straight down,
/// turning toward the way the figure faces (90 is forward, 180 up, -90 back). The torso's is
/// from upright, leaning forward. The far arm and leg follow the near ones unless set.
struct Pose {
    var lean = 0.0
    var upperArm = 0.0, forearm = 0.0, thigh = 0.0, shin = 0.0
    var farUpperArm: Double?, farForearm: Double?, farThigh: Double?, farShin: Double?
    /// How far the whole body rises, as in a calf raise or a jump.
    var lift = 0.0

    func blended(with other: Pose, _ t: Double) -> Pose {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        func mix(_ a: Double?, _ b: Double?, or near: (Double, Double)) -> Double { mix(a ?? near.0, b ?? near.1) }
        var pose = Pose(lean: mix(lean, other.lean), upperArm: mix(upperArm, other.upperArm), forearm: mix(forearm, other.forearm),
                        thigh: mix(thigh, other.thigh), shin: mix(shin, other.shin), lift: mix(lift, other.lift))
        pose.farUpperArm = mix(farUpperArm, other.farUpperArm, or: (upperArm, other.upperArm))
        pose.farForearm = mix(farForearm, other.farForearm, or: (forearm, other.forearm))
        pose.farThigh = mix(farThigh, other.farThigh, or: (thigh, other.thigh))
        pose.farShin = mix(farShin, other.farShin, or: (shin, other.shin))
        return pose
    }
}

/// The joints of a pose, with the hip at the origin (y grows downward).
struct Joints {
    static let torso = 28.0, head = 37.0, upperArm = 14.0, forearm = 13.0, thigh = 18.0, shin = 18.0

    var hip = CGPoint.zero, shoulder, head, elbow, hand, knee, foot, farElbow, farHand, farKnee, farFoot: CGPoint

    init(_ pose: Pose) {
        func limb(_ degrees: Double) -> CGVector {
            CGVector(dx: sin(degrees * .pi / 180), dy: cos(degrees * .pi / 180))
        }
        func step(_ from: CGPoint, _ degrees: Double, _ length: Double) -> CGPoint {
            let d = limb(degrees)
            return CGPoint(x: from.x + d.dx * length, y: from.y + d.dy * length)
        }
        let up = CGVector(dx: sin(pose.lean * .pi / 180), dy: -cos(pose.lean * .pi / 180))
        shoulder = CGPoint(x: up.dx * Self.torso, y: up.dy * Self.torso)
        head = CGPoint(x: up.dx * Self.head, y: up.dy * Self.head)
        elbow = step(shoulder, pose.upperArm, Self.upperArm)
        hand = step(elbow, pose.forearm, Self.forearm)
        knee = step(.zero, pose.thigh, Self.thigh)
        foot = step(knee, pose.shin, Self.shin)
        farElbow = step(shoulder, pose.farUpperArm ?? pose.upperArm, Self.upperArm)
        farHand = step(farElbow, pose.farForearm ?? pose.forearm, Self.forearm)
        farKnee = step(.zero, pose.farThigh ?? pose.thigh, Self.thigh)
        farFoot = step(farKnee, pose.farShin ?? pose.shin, Self.shin)
    }

    var all: [CGPoint] { [hip, shoulder, head, elbow, hand, knee, foot, farElbow, farHand, farKnee, farFoot] }

    func moved(by offset: CGVector) -> Joints {
        var joints = self
        func move(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + offset.dx, y: p.y + offset.dy) }
        joints.hip = move(hip); joints.shoulder = move(shoulder); joints.head = move(head)
        joints.elbow = move(elbow); joints.hand = move(hand); joints.knee = move(knee); joints.foot = move(foot)
        joints.farElbow = move(farElbow); joints.farHand = move(farHand); joints.farKnee = move(farKnee); joints.farFoot = move(farFoot)
        return joints
    }
}

/// One rep of an exercise: where it starts and ends, what stays put, and what's held or used.
struct Movement {
    /// The point that doesn't move: the feet on the floor, the hands on a bar, or the hips on a seat.
    enum Anchor { case feet, hands, hips }

    enum Prop {
        /// One in each hand, or only the near one.
        case dumbbells, dumbbell
        case barbell, kettlebell
        /// Lying on it, under the torso.
        case bench
        /// Under the shoulders, for a hip thrust.
        case shoulderBench
        /// A bar held overhead or at the sides, where the hands are at the start.
        case bar
        /// Sitting on it.
        case seat
        /// A cable from the hand to a pulley, at a point relative to the start's hand.
        case cable(dx: Double, dy: Double)
        /// A barbell resting on the hips.
        case hipBar
    }

    let start: Pose
    let end: Pose
    var anchor = Anchor.feet
    var props: [Prop] = []

    // swiftlint:disable:next cyclomatic_complexity function_body_length
    static func of(_ exercise: LibraryExercise) -> Movement {
        let name = exercise.name.lowercased()
        func has(_ words: String...) -> Bool { words.contains { name.contains($0) } }
        let standing = Pose()

        if has("push-up", "push up", "pushup") {
            return Movement(start: Pose(lean: 63, thigh: -63, shin: -63), end: Pose(lean: 79, upperArm: -98, thigh: -79, shin: -79))
        }
        if has("mountain climber") {
            return Movement(start: Pose(lean: 63, thigh: -63, shin: -63),
                            end: Pose(lean: 63, thigh: -63, shin: -63, farThigh: 60, farShin: -40))
        }
        if has("plank") {
            return Movement(start: Pose(lean: 75, forearm: 90, thigh: -75, shin: -75), end: Pose(lean: 77, forearm: 90, thigh: -77, shin: -77))
        }
        if has("bench") {
            return Movement(start: Pose(lean: 90, upperArm: 180, forearm: 180, thigh: -90, shin: 0),
                            end: Pose(lean: 90, upperArm: 80, forearm: 180, thigh: -90, shin: 0), props: [.bench, .barbell])
        }
        if has("fly") {
            return Movement(start: Pose(lean: 90, upperArm: 180, forearm: 180, thigh: -90, shin: 0),
                            end: Pose(lean: 90, upperArm: 100, forearm: 125, thigh: -90, shin: 0), props: [.bench, .dumbbells])
        }
        if has("dip") {
            return Movement(start: Pose(lean: 10, thigh: 30, shin: -60), end: Pose(lean: 25, upperArm: -75, thigh: 30, shin: -60),
                            anchor: .hands, props: [.bar])
        }
        if has("pull-up", "pull up", "chin-up", "chin up") {
            return Movement(start: Pose(upperArm: 180, forearm: 180, shin: -30), end: Pose(upperArm: 25, forearm: 165, shin: -30),
                            anchor: .hands, props: [.bar])
        }
        if has("pulldown") {
            return Movement(start: Pose(lean: -10, upperArm: 180, forearm: 180, thigh: 90, shin: 0),
                            end: Pose(lean: -10, upperArm: 25, forearm: 165, thigh: 90, shin: 0),
                            anchor: .hips, props: [.seat, .cable(dx: 0, dy: -30), .barbell])
        }
        if has("rowing machine", "rower") {
            return Movement(start: Pose(lean: 25, upperArm: 95, forearm: 95, thigh: 150, shin: 30),
                            end: Pose(lean: -20, upperArm: -30, forearm: 85, thigh: 95, shin: 95), anchor: .hips, props: [.seat])
        }
        if has("cable row", "seated row") {
            return Movement(start: Pose(lean: 15, upperArm: 90, forearm: 90, thigh: 85, shin: 80),
                            end: Pose(lean: -5, upperArm: -45, forearm: 70, thigh: 85, shin: 80),
                            anchor: .hips, props: [.seat, .cable(dx: 30, dy: 0)])
        }
        if has("row") {
            return Movement(start: Pose(lean: 70, thigh: 20, shin: 10, farUpperArm: 25, farForearm: 25),
                            end: Pose(lean: 70, upperArm: -70, forearm: 5, thigh: 20, shin: 10, farUpperArm: 25, farForearm: 25),
                            props: [.dumbbell])
        }
        if has("face pull") {
            return Movement(start: Pose(upperArm: 95, forearm: 95), end: Pose(upperArm: 120, forearm: 220), props: [.cable(dx: 30, dy: 0)])
        }
        if has("romanian") {
            return Movement(start: standing, end: Pose(lean: 75, upperArm: -5, forearm: -5, thigh: 15), props: [.dumbbells])
        }
        if has("deadlift") {
            return Movement(start: Pose(lean: 55, upperArm: -10, forearm: -10, thigh: 35, shin: 15), end: standing, props: [.barbell])
        }
        if has("swing") {
            return Movement(start: Pose(lean: 60, upperArm: -25, forearm: -25, thigh: 25, shin: 10),
                            end: Pose(lean: -5, upperArm: 90, forearm: 90), props: [.kettlebell])
        }
        if has("lunge", "split squat") {
            return Movement(start: Pose(thigh: 20, shin: 0, farThigh: -20, farShin: -20),
                            end: Pose(thigh: 80, shin: -5, farThigh: -25, farShin: -100), props: [.dumbbells])
        }
        if has("goblet") {
            return Movement(start: Pose(lean: 5, upperArm: 15, forearm: 165), end: Pose(lean: 40, upperArm: 15, forearm: 165, thigh: 80, shin: -25),
                            props: [.dumbbell])
        }
        if has("squat") {
            return Movement(start: Pose(lean: 5, upperArm: 90, forearm: 90), end: Pose(lean: 40, upperArm: 90, forearm: 90, thigh: 80, shin: -25))
        }
        if has("leg press") {
            return Movement(start: Pose(lean: -50, upperArm: -20, forearm: 20, thigh: 150, shin: 40),
                            end: Pose(lean: -50, upperArm: -20, forearm: 20, thigh: 105, shin: 100), anchor: .hips, props: [.seat])
        }
        if has("calf") {
            return Movement(start: standing, end: Pose(lift: 4))
        }
        if has("hip thrust") {
            return Movement(start: Pose(lean: -70, upperArm: -60, forearm: -90, thigh: 120, shin: 0),
                            end: Pose(lean: -92, upperArm: -60, forearm: -90, thigh: 95, shin: -10), props: [.shoulderBench, .hipBar])
        }
        if has("bridge") {
            return Movement(start: Pose(lean: -90, upperArm: -60, forearm: -90, thigh: 135, shin: -10),
                            end: Pose(lean: -112, upperArm: -60, forearm: -90, thigh: 100, shin: -20))
        }
        if has("dead bug") {
            return Movement(start: Pose(lean: -90, upperArm: 180, forearm: 180, thigh: 180, shin: 90),
                            end: Pose(lean: -90, upperArm: -90, forearm: -90, thigh: 95, shin: 95,
                                      farUpperArm: 180, farForearm: 180, farThigh: 180, farShin: 90))
        }
        if has("pallof") {
            return Movement(start: Pose(upperArm: 20, forearm: 160), end: Pose(upperArm: 90, forearm: 90), props: [.cable(dx: 30, dy: 0)])
        }
        if has("shoulder press", "overhead press", "military") {
            return Movement(start: Pose(upperArm: 30, forearm: 180), end: Pose(upperArm: 175, forearm: 180), props: [.dumbbells])
        }
        if has("raise") {
            return Movement(start: Pose(upperArm: 5, forearm: 10), end: Pose(upperArm: 90, forearm: 95), props: [.dumbbells])
        }
        if has("curl") {
            return Movement(start: standing, end: Pose(upperArm: 10, forearm: 150), props: [.dumbbells])
        }
        if has("pushdown") {
            return Movement(start: Pose(upperArm: 0, forearm: 100), end: standing, props: [.cable(dx: 4, dy: -40)])
        }
        if has("extension") {
            return Movement(start: Pose(upperArm: 175, forearm: 175), end: Pose(upperArm: 170, forearm: 320), props: [.dumbbell])
        }
        if has("carry", "walk") {
            return Movement(start: Pose(thigh: 15, shin: 0, farThigh: -15, farShin: -25),
                            end: Pose(thigh: -15, shin: -25, farThigh: 15, farShin: 0), props: [.dumbbells])
        }
        if has("rope", "jump") {
            return Movement(start: Pose(upperArm: 10, forearm: 70), end: Pose(upperArm: 10, forearm: 70, thigh: 10, shin: -10, lift: 4))
        }
        if has("mobility", "stretch", "flow") {
            return Movement(start: standing, end: Pose(lean: -8, upperArm: 175, forearm: 178))
        }

        // Anything else, by what it trains.
        switch exercise.muscleGroup.lowercased() {
        case "legs", "glutes":
            return Movement(start: Pose(lean: 5, upperArm: 90, forearm: 90), end: Pose(lean: 40, upperArm: 90, forearm: 90, thigh: 80, shin: -25))
        case "chest":
            return Movement(start: Pose(lean: 63, thigh: -63, shin: -63), end: Pose(lean: 79, upperArm: -98, thigh: -79, shin: -79))
        case "back":
            return Movement(start: Pose(lean: 70, thigh: 20, shin: 10), end: Pose(lean: 70, upperArm: -70, forearm: 5, thigh: 20, shin: 10))
        case "shoulders":
            return Movement(start: Pose(upperArm: 30, forearm: 180), end: Pose(upperArm: 175, forearm: 180))
        case "arms":
            return Movement(start: standing, end: Pose(upperArm: 10, forearm: 150))
        case "core":
            return Movement(start: Pose(lean: 75, forearm: 90, thigh: -75, shin: -75), end: Pose(lean: 77, forearm: 90, thigh: -77, shin: -77))
        default:
            return Movement(start: Pose(thigh: 15, farThigh: -15), end: Pose(thigh: -15, farThigh: 15))
        }
    }

    /// The joints at a point in the rep, 0 the start and 1 the end, with the anchor held still.
    func joints(at t: Double) -> Joints {
        let pose = start.blended(with: end, t)
        let joints = Joints(pose)
        let fixed: CGPoint = switch anchor {
        case .feet: joints.foot
        case .hands: joints.hand
        case .hips: joints.hip
        }
        return joints.moved(by: CGVector(dx: -fixed.x, dy: -fixed.y - pose.lift))
    }
}

/// How strongly each part of the body is colored: by the exercise's main muscles, and half for
/// the helping ones.
struct Shades {
    enum Part { case torso, upperArm, forearm, thigh, shin }

    private var levels: [Part: Double] = [:]

    init(primary: [String], secondary: [String]) {
        func parts(_ muscle: String) -> [Part] {
            switch muscle {
            case "chest": [.torso, .upperArm]
            case "shoulders", "biceps", "triceps": [.upperArm]
            case "forearms": [.forearm]
            case "abs", "obliques", "traps", "lats", "upperBack", "lowerBack": [.torso]
            case "glutes", "quads", "hamstrings", "adductors": [.thigh]
            case "calves": [.shin]
            default: []
            }
        }
        secondary.flatMap(parts).forEach { levels[$0] = 0.5 }
        primary.flatMap(parts).forEach { levels[$0] = 1 }
    }

    /// The parts not worked, soft like the body map's base.
    static let rest = Color(uiColor: .systemGray3)

    func color(_ part: Part) -> Color {
        guard let level = levels[part] else { return Self.rest }
        return Flow.train.solid.opacity(0.35 + 0.65 * level)
    }
}

/// Draws one frame, scaled so the whole rep fits the space the same way at every frame.
struct FigureDrawing {
    let movement: Movement
    let shades: Shades
    let size: CGSize

    /// Everything either end of the rep reaches, with the props, so the scale never changes.
    private var bounds: CGRect {
        let points = [0.0, 0.5, 1].flatMap { movement.joints(at: $0).all }
        var rect = CGRect(origin: points[0], size: .zero)
        for point in points { rect = rect.union(CGRect(origin: point, size: .zero)) }
        rect = rect.insetBy(dx: -10, dy: -10)
        // Room for a ground line under the feet, and for a pulley or bar out of reach.
        rect = rect.union(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + 6))
        let hand = movement.joints(at: 0).hand
        for prop in movement.props {
            if case .cable(let dx, let dy) = prop {
                rect = rect.union(CGRect(x: hand.x + dx - 4, y: hand.y + dy - 4, width: 8, height: 8))
            }
        }
        return rect
    }

    func draw(in context: inout GraphicsContext, at t: Double, faint: Bool = false) {
        let bounds = bounds
        let scale = min(size.width / bounds.width, size.height / bounds.height)
        var context = context
        context.translateBy(x: (size.width - bounds.width * scale) / 2 - bounds.minX * scale,
                            y: (size.height - bounds.height * scale) / 2 - bounds.minY * scale)
        context.scaleBy(x: scale, y: scale)
        if faint { context.opacity = 0.3 }

        let start = movement.joints(at: 0)
        let joints = movement.joints(at: t)
        let prop = GraphicsContext.Shading.color(Color.inkMuted.opacity(0.55))

        // The floor, under the lowest point of the rep, when something stands on it.
        let floor = ([0.0, 1].flatMap { movement.joints(at: $0).all.map(\.y) }.max() ?? 0) + 4
        if movement.anchor != .hands {
            context.stroke(Path { $0.move(to: CGPoint(x: bounds.minX + 4, y: floor)); $0.addLine(to: CGPoint(x: bounds.maxX - 4, y: floor)) },
                           with: prop, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
        }

        func line(_ a: CGPoint, _ b: CGPoint, _ color: Color, width: Double = 6.5) {
            context.stroke(Path { $0.move(to: a); $0.addLine(to: b) }, with: .color(color),
                           style: StrokeStyle(lineWidth: width, lineCap: .round))
        }

        // Props behind the body.
        for item in movement.props {
            switch item {
            case .bench:
                let top = max(joints.hip.y, joints.shoulder.y) + 5.5
                let rect = CGRect(x: min(joints.hip.x, joints.shoulder.x) - 4, y: top, width: abs(joints.shoulder.x - joints.hip.x) + 12, height: 3.5)
                context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: prop)
            case .shoulderBench:
                let top = start.shoulder.y + 5
                let rect = CGRect(x: start.shoulder.x - 8, y: top, width: 14, height: max(4, floor - top))
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: prop)
            case .seat:
                context.fill(Path(roundedRect: CGRect(x: joints.hip.x - 9, y: joints.hip.y + 4.5, width: 18, height: 4), cornerRadius: 1.5), with: prop)
            case .bar:
                line(CGPoint(x: start.hand.x - 16, y: start.hand.y), CGPoint(x: start.hand.x + 16, y: start.hand.y), Color.inkMuted.opacity(0.55), width: 2.5)
            case .cable(let dx, let dy):
                let pulley = CGPoint(x: start.hand.x + dx, y: start.hand.y + dy)
                context.stroke(Path { $0.move(to: pulley); $0.addLine(to: joints.hand) }, with: prop, style: StrokeStyle(lineWidth: 1))
                context.fill(Path(ellipseIn: CGRect(x: pulley.x - 2.5, y: pulley.y - 2.5, width: 5, height: 5)), with: prop)
            default:
                break
            }
        }

        // The far side, then the body, then the near side.
        let far = 0.45
        line(joints.hip, joints.farKnee, shades.color(.thigh).opacity(far))
        line(joints.farKnee, joints.farFoot, shades.color(.shin).opacity(far))
        line(joints.shoulder, joints.farElbow, shades.color(.upperArm).opacity(far), width: 5.5)
        line(joints.farElbow, joints.farHand, shades.color(.forearm).opacity(far), width: 5)
        line(joints.hip, joints.shoulder, shades.color(.torso), width: 9)
        context.fill(Path(ellipseIn: CGRect(x: joints.head.x - 5.5, y: joints.head.y - 5.5, width: 11, height: 11)), with: .color(Shades.rest))
        line(joints.hip, joints.knee, shades.color(.thigh))
        line(joints.knee, joints.foot, shades.color(.shin))
        line(joints.shoulder, joints.elbow, shades.color(.upperArm), width: 5.5)
        line(joints.elbow, joints.hand, shades.color(.forearm), width: 5)

        // What's held, in front.
        let weight = GraphicsContext.Shading.color(Color.ink.opacity(0.7))
        func dumbbell(_ at: CGPoint) {
            context.fill(Path(roundedRect: CGRect(x: at.x - 5, y: at.y - 2.2, width: 10, height: 4.4), cornerRadius: 1.5), with: weight)
        }
        for item in movement.props {
            switch item {
            case .dumbbells:
                dumbbell(joints.farHand)
                dumbbell(joints.hand)
            case .dumbbell:
                dumbbell(joints.hand)
            case .barbell:
                context.fill(Path(ellipseIn: CGRect(x: joints.hand.x - 6, y: joints.hand.y - 6, width: 12, height: 12)), with: weight)
            case .hipBar:
                context.fill(Path(ellipseIn: CGRect(x: joints.hip.x - 6, y: joints.hip.y - 12, width: 12, height: 12)), with: weight)
            case .kettlebell:
                context.fill(Path(ellipseIn: CGRect(x: joints.hand.x - 4.5, y: joints.hand.y + 1, width: 9, height: 9)), with: weight)
            default:
                break
            }
        }
    }
}
