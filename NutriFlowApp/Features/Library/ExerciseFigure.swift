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

/// The joints of a pose, with the hip at the origin (y grows downward), at a person's
/// proportions: the legs as long as the torso and head together, the arms reaching mid-thigh.
struct Joints {
    static let torso = 50.0, neck = 7.0, headRadius = 11.0, upperArm = 31.0, forearm = 27.0, handLength = 8.0
    static let thigh = 44.0, shin = 43.0, footLength = 15.0

    var hip = CGPoint.zero
    var shoulder, head, elbow, hand, knee, foot, toe: CGPoint
    var farElbow, farHand, farKnee, farFoot, farToe: CGPoint

    init(_ pose: Pose) {
        func step(_ from: CGPoint, _ degrees: Double, _ length: Double) -> CGPoint {
            CGPoint(x: from.x + sin(degrees * .pi / 180) * length, y: from.y + cos(degrees * .pi / 180) * length)
        }
        let up = CGVector(dx: sin(pose.lean * .pi / 180), dy: -cos(pose.lean * .pi / 180))
        shoulder = CGPoint(x: up.dx * Self.torso, y: up.dy * Self.torso)
        let reach = Self.torso + Self.neck + Self.headRadius
        head = CGPoint(x: up.dx * reach, y: up.dy * reach)
        elbow = step(shoulder, pose.upperArm, Self.upperArm)
        hand = step(elbow, pose.forearm, Self.forearm)
        knee = step(.zero, pose.thigh, Self.thigh)
        foot = step(knee, pose.shin, Self.shin)
        // The foot points forward, square to the shin.
        toe = step(foot, pose.shin + 90, Self.footLength)
        let farShin = pose.farShin ?? pose.shin
        farElbow = step(shoulder, pose.farUpperArm ?? pose.upperArm, Self.upperArm)
        farHand = step(farElbow, pose.farForearm ?? pose.forearm, Self.forearm)
        farKnee = step(.zero, pose.farThigh ?? pose.thigh, Self.thigh)
        farFoot = step(farKnee, farShin, Self.shin)
        farToe = step(farFoot, farShin + 90, Self.footLength)
    }

    var all: [CGPoint] { [hip, shoulder, head, elbow, hand, knee, foot, toe, farElbow, farHand, farKnee, farFoot, farToe] }

    func moved(by offset: CGVector) -> Joints {
        var joints = self
        func move(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x + offset.dx, y: p.y + offset.dy) }
        joints.hip = move(hip); joints.shoulder = move(shoulder); joints.head = move(head)
        joints.elbow = move(elbow); joints.hand = move(hand); joints.knee = move(knee); joints.foot = move(foot); joints.toe = move(toe)
        joints.farElbow = move(farElbow); joints.farHand = move(farHand); joints.farKnee = move(farKnee)
        joints.farFoot = move(farFoot); joints.farToe = move(farToe)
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
            return Movement(start: standing, end: Pose(lift: 10))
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
            return Movement(start: Pose(upperArm: 10, forearm: 70), end: Pose(upperArm: 10, forearm: 70, thigh: 10, shin: -10, lift: 10))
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

/// How strongly each muscle is worked: 1 for the exercise's main muscles, half for the helping
/// ones, as on the body map.
struct Shades {
    private var levels: [String: Double] = [:]

    init(primary: [String], secondary: [String]) {
        secondary.forEach { levels[$0] = 0.5 }
        primary.forEach { levels[$0] = 1 }
    }

    /// The most worked of a region's muscles.
    func level(_ muscles: [String]) -> Double { muscles.map { levels[$0] ?? 0 }.max() ?? 0 }

    /// The body map's colors: Train's, by how much, or the plain muscle color.
    func color(_ muscles: [String]) -> Color {
        let level = level(muscles)
        return level > 0 ? Flow.train.solid.opacity(0.3 + 0.7 * level) : Color.border
    }
}

/// A body part in profile: its outline along the bone, on the front and the back, and the
/// muscles that lie on it.
private struct BodyPart {
    /// Along the bone (0 at the first joint), how far the outline stands off it in front and behind.
    let profile: [(t: Double, front: Double, back: Double)]
    /// Which side is the front: +1 when it's to the left of the bone going from the first joint
    /// to the second, as for a limb hanging down facing forward.
    var frontSign = 1.0
    /// Muscle regions: where along the bone, which side, and which muscles.
    let regions: [(from: Double, to: Double, side: Side, muscles: [String])]

    enum Side { case front, back, both }

    func width(at t: Double) -> (front: Double, back: Double) {
        guard let upper = profile.firstIndex(where: { $0.t >= t }) else { return (profile.last!.front, profile.last!.back) }
        if upper == 0 { return (profile[0].front, profile[0].back) }
        let a = profile[upper - 1], b = profile[upper]
        let k = (t - a.t) / max(b.t - a.t, 0.0001)
        return (a.front + (b.front - a.front) * k, a.back + (b.back - a.back) * k)
    }

    /// Points along one side, from `from` to `to`; offset 0 is the bone itself.
    private func edge(_ a: CGPoint, _ b: CGPoint, from: Double, to: Double, side: Side?, inset: Double) -> [CGPoint] {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max(hypot(dx, dy), 0.0001)
        let normal = CGVector(dx: dy / length * frontSign, dy: -dx / length * frontSign)
        return (0...10).map { i in
            let t = from + (to - from) * Double(i) / 10
            let w = width(at: t)
            let offset: Double = switch side {
            case .front: max(w.front - inset, 0)
            case .back: -max(w.back - inset, 0)
            case .both, nil: 0
            }
            return CGPoint(x: a.x + dx * t + normal.dx * offset, y: a.y + dy * t + normal.dy * offset)
        }
    }

    /// The whole outline, rounded at both joints.
    func outline(_ a: CGPoint, _ b: CGPoint) -> Path {
        var path = Path()
        let front = edge(a, b, from: 0, to: 1, side: .front, inset: 0)
        let back = edge(a, b, from: 0, to: 1, side: .back, inset: 0)
        path.addLines(front + back.reversed())
        path.closeSubpath()
        let start = width(at: 0), end = width(at: 1)
        let r0 = (start.front + start.back) / 2, r1 = (end.front + end.back) / 2
        path.addEllipse(in: CGRect(x: a.x - r0, y: a.y - r0, width: r0 * 2, height: r0 * 2))
        path.addEllipse(in: CGRect(x: b.x - r1, y: b.y - r1, width: r1 * 2, height: r1 * 2))
        return path
    }

    /// One muscle region, a little inside the outline so the muscles read apart.
    func region(_ a: CGPoint, _ b: CGPoint, from: Double, to: Double, side: Side) -> Path {
        let inset = 1.2
        switch side {
        case .front:
            return sided(outer: edge(a, b, from: from, to: to, side: .front, inset: inset), a, b, from: from, to: to, towardFront: true)
        case .back:
            return sided(outer: edge(a, b, from: from, to: to, side: .back, inset: inset), a, b, from: from, to: to, towardFront: false)
        case .both:
            let front = edge(a, b, from: from, to: to, side: .front, inset: inset)
            let back = edge(a, b, from: from, to: to, side: .back, inset: inset)
            var path = Path()
            path.addLines(front + back.reversed())
            path.closeSubpath()
            return path
        }
    }

    /// A region on one side: from its outer edge back to just off the bone.
    private func sided(outer: [CGPoint], _ a: CGPoint, _ b: CGPoint, from: Double, to: Double, towardFront: Bool) -> Path {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = max(hypot(dx, dy), 0.0001)
        let normal = CGVector(dx: dy / length * frontSign, dy: -dx / length * frontSign)
        let gap = towardFront ? 0.6 : -0.6
        let spine = (0...10).map { i -> CGPoint in
            let t = from + (to - from) * Double(i) / 10
            return CGPoint(x: a.x + dx * t + normal.dx * gap, y: a.y + dy * t + normal.dy * gap)
        }
        var path = Path()
        path.addLines(outer + spine.reversed())
        path.closeSubpath()
        return path
    }

    // The body's parts, in profile.
    static let torso = BodyPart(
        profile: [(0, 9, 11), (0.15, 9.5, 12.5), (0.38, 8.5, 7.5), (0.68, 11.5, 9.5), (0.9, 10, 10), (1, 7, 8)],
        frontSign: -1,
        regions: [(0.02, 0.3, .back, ["glutes"]), (0.32, 0.55, .back, ["lowerBack"]),
                  (0.57, 0.98, .back, ["lats", "upperBack", "traps"]),
                  (0.12, 0.55, .front, ["abs", "obliques"]), (0.58, 0.95, .front, ["chest"])])
    static let thigh = BodyPart(
        profile: [(0, 8, 9), (0.3, 8, 8), (0.7, 6.5, 5.5), (1, 4.8, 4.5)],
        regions: [(0.1, 0.9, .front, ["quads"]), (0.12, 0.88, .back, ["hamstrings", "adductors"])])
    static let shin = BodyPart(
        profile: [(0, 4.6, 4.6), (0.3, 3.6, 6.5), (0.75, 2.8, 3.2), (1, 2.6, 2.6)],
        regions: [(0.08, 0.72, .back, ["calves"])])
    static let upperArm = BodyPart(
        profile: [(0, 6.2, 6.2), (0.25, 5.6, 5.8), (0.55, 4.8, 4.8), (1, 3.6, 3.6)],
        regions: [(0, 0.3, .both, ["shoulders"]), (0.33, 0.9, .front, ["biceps"]), (0.33, 0.92, .back, ["triceps"])])
    static let forearm = BodyPart(
        profile: [(0, 3.6, 3.6), (0.25, 4.2, 4.2), (1, 2.4, 2.4)],
        regions: [(0.06, 0.78, .both, ["forearms"])])
    static let foot = BodyPart(profile: [(0, 2.8, 3), (1, 1.6, 1.4)], regions: [])
    static let hand = BodyPart(profile: [(0, 2.4, 2.4), (1, 2, 2)], regions: [])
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
        rect = rect.insetBy(dx: -18, dy: -18)
        let hand = movement.joints(at: 0).hand
        for prop in movement.props {
            if case .cable(let dx, let dy) = prop {
                rect = rect.union(CGRect(x: hand.x + dx * 2.4 - 6, y: hand.y + dy * 2.4 - 6, width: 12, height: 12))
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
        let j = movement.joints(at: t)
        let propColor = Color.inkMuted.opacity(0.5)
        let prop = GraphicsContext.Shading.color(propColor)
        let floor = ([0.0, 1].flatMap { movement.joints(at: $0).all.map(\.y) }.max() ?? 0) + 4

        if movement.anchor != .hands {
            context.stroke(Path { $0.move(to: CGPoint(x: bounds.minX + 6, y: floor)); $0.addLine(to: CGPoint(x: bounds.maxX - 6, y: floor)) },
                           with: prop, style: StrokeStyle(lineWidth: 2, lineCap: .round))
        }

        // Props behind the body.
        for item in movement.props {
            switch item {
            case .bench:
                let top = max(j.hip.y, j.shoulder.y) + 12
                let left = min(j.hip.x, j.shoulder.x) - 10, right = max(j.hip.x, j.shoulder.x) + 10
                context.fill(Path(roundedRect: CGRect(x: left, y: top, width: right - left, height: 7), cornerRadius: 3), with: prop)
                for x in [left + 8, right - 8] {
                    context.fill(Path(CGRect(x: x - 2, y: top + 7, width: 4, height: max(0, floor - top - 7))), with: prop)
                }
            case .shoulderBench:
                let top = start.shoulder.y + 10
                context.fill(Path(roundedRect: CGRect(x: start.shoulder.x - 16, y: top, width: 30, height: max(6, floor - top)), cornerRadius: 3), with: prop)
            case .seat:
                context.fill(Path(roundedRect: CGRect(x: j.hip.x - 18, y: j.hip.y + 10, width: 36, height: 7), cornerRadius: 3), with: prop)
            case .bar:
                context.stroke(Path { $0.move(to: CGPoint(x: start.hand.x - 34, y: start.hand.y)); $0.addLine(to: CGPoint(x: start.hand.x + 34, y: start.hand.y)) },
                               with: prop, style: StrokeStyle(lineWidth: 4, lineCap: .round))
            case .cable(let dx, let dy):
                let pulley = CGPoint(x: start.hand.x + dx * 2.4, y: start.hand.y + dy * 2.4)
                context.stroke(Path { $0.move(to: pulley); $0.addLine(to: j.hand) }, with: prop, style: StrokeStyle(lineWidth: 1.5))
                context.fill(Path(ellipseIn: CGRect(x: pulley.x - 4, y: pulley.y - 4, width: 8, height: 8)), with: prop)
            default:
                break
            }
        }

        let base = Color.surfaceMuted
        let gap = Color.surface
        func part(_ part: BodyPart, _ a: CGPoint, _ b: CGPoint, far: Bool = false) {
            var layer = context
            if far { layer.opacity *= 0.5 }
            layer.fill(part.outline(a, b), with: .color(base))
            for region in part.regions {
                let path = part.region(a, b, from: region.from, to: region.to, side: region.side)
                layer.fill(path, with: .color(shades.color(region.muscles)))
                layer.stroke(path, with: .color(gap.opacity(0.7)), lineWidth: 0.6)
            }
        }
        func handEnd(_ wrist: CGPoint, _ elbow: CGPoint) -> CGPoint {
            let dx = wrist.x - elbow.x, dy = wrist.y - elbow.y, l = max(hypot(dx, dy), 0.001)
            return CGPoint(x: wrist.x + dx / l * Joints.handLength, y: wrist.y + dy / l * Joints.handLength)
        }

        // The far side, faded, then the torso and head, then the near side.
        part(.thigh, j.hip, j.farKnee, far: true)
        part(.shin, j.farKnee, j.farFoot, far: true)
        part(.foot, j.farFoot, j.farToe, far: true)
        part(.upperArm, j.shoulder, j.farElbow, far: true)
        part(.forearm, j.farElbow, j.farHand, far: true)
        part(.hand, j.farHand, handEnd(j.farHand, j.farElbow), far: true)

        part(.torso, j.hip, j.shoulder)
        let neckTop = CGPoint(x: j.shoulder.x + (j.head.x - j.shoulder.x) * 0.55, y: j.shoulder.y + (j.head.y - j.shoulder.y) * 0.55)
        context.stroke(Path { $0.move(to: j.shoulder); $0.addLine(to: neckTop) }, with: .color(base), style: StrokeStyle(lineWidth: 9, lineCap: .round))
        let r = Joints.headRadius
        context.fill(Path(ellipseIn: CGRect(x: j.head.x - r * 0.9, y: j.head.y - r, width: r * 1.8, height: r * 2)), with: .color(base))

        part(.thigh, j.hip, j.knee)
        part(.shin, j.knee, j.foot)
        part(.foot, j.foot, j.toe)
        part(.upperArm, j.shoulder, j.elbow)
        part(.forearm, j.elbow, j.hand)
        part(.hand, j.hand, handEnd(j.hand, j.elbow))

        // What's held, in front.
        let weight = GraphicsContext.Shading.color(Color.ink.opacity(0.75))
        let grip = handEnd(j.hand, j.elbow), farGrip = handEnd(j.farHand, j.farElbow)
        func dumbbell(_ at: CGPoint, faded: Bool = false) {
            var layer = context
            if faded { layer.opacity *= 0.5 }
            layer.fill(Path(roundedRect: CGRect(x: at.x - 4, y: at.y - 10, width: 8, height: 20), cornerRadius: 2.5), with: weight)
            layer.fill(Path(CGRect(x: at.x - 1.5, y: at.y - 10, width: 3, height: 20)), with: weight)
        }
        for item in movement.props {
            switch item {
            case .dumbbells:
                dumbbell(farGrip, faded: true)
                dumbbell(grip)
            case .dumbbell:
                dumbbell(grip)
            case .barbell:
                context.fill(Path(ellipseIn: CGRect(x: grip.x - 15, y: grip.y - 15, width: 30, height: 30)), with: weight)
                context.fill(Path(ellipseIn: CGRect(x: grip.x - 3, y: grip.y - 3, width: 6, height: 6)), with: .color(Color.surface))
            case .hipBar:
                context.fill(Path(ellipseIn: CGRect(x: j.hip.x - 15, y: j.hip.y - 30, width: 30, height: 30)), with: weight)
            case .kettlebell:
                context.fill(Path(ellipseIn: CGRect(x: grip.x - 9, y: grip.y + 2, width: 18, height: 18)), with: weight)
                context.stroke(Path(ellipseIn: CGRect(x: grip.x - 5, y: grip.y - 4, width: 10, height: 10)), with: weight, lineWidth: 2.5)
            default:
                break
            }
        }
    }
}
