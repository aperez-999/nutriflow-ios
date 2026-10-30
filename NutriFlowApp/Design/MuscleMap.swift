import SwiftUI

/// The front and back body map, the website's (frontend/src/components/Library/AnatomyFigure.jsx):
/// the same shapes, so a muscle looks the same on both. Muscle ids match the exercise library.
/// Each muscle is filled by how much it is worked, from 0 (untouched) to 1 (most).
struct MuscleMap: View {
    /// Muscle id → how much it is worked, 0...1.
    let levels: [String: Double]
    var height: CGFloat = 200

    /// Main muscles full, helping ones half.
    init(primary: [String], secondary: [String] = [], height: CGFloat = 200) {
        var levels: [String: Double] = [:]
        secondary.forEach { levels[$0] = 0.5 }
        primary.forEach { levels[$0] = 1 }
        self.levels = levels
        self.height = height
    }

    init(levels: [String: Double], height: CGFloat = 200) {
        self.levels = levels
        self.height = height
    }

    var body: some View {
        Canvas { context, size in
            // The website's viewBox: x 8...232, y 6...238.
            let scale = min(size.width / 224, size.height / 232)
            context.translateBy(x: (size.width - 224 * scale) / 2 - 8 * scale, y: -6 * scale)
            context.scaleBy(x: scale, y: scale)

            let base = GraphicsContext.Shading.color(Color.surfaceMuted)
            context.fill(Path(ellipseIn: CGRect(x: 48, y: 9, width: 24, height: 24)), with: base)
            context.fill(Path(ellipseIn: CGRect(x: 168, y: 9, width: 24, height: 24)), with: base)
            context.fill(Anatomy.frontBase, with: base)
            context.fill(Anatomy.backBase, with: base)

            for (id, path) in Anatomy.muscles {
                let level = levels[id] ?? 0
                let color = level > 0 ? Flow.train.solid.opacity(0.3 + 0.7 * level) : Color.border
                context.fill(path, with: .color(color))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(description)
    }

    private var description: String {
        let worked = levels.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map { Anatomy.name($0.key) }
        return worked.isEmpty ? "Body map, nothing worked" : "Works " + worked.joined(separator: ", ")
    }
}

/// The figure's shapes, parsed once from the website's SVG path data.
enum Anatomy {
    /// Left-side shapes; each is mirrored to the right.
    private static let front: [String: String] = [
        "shoulders": "M41,43 C33,43 27,48 26,57 C30,57 35,55 41,51 Z",
        "chest": "M58,46 L44,47 C39,50 38,60 41,66 C47,70 54,70 58,68 Z",
        "biceps": "M26,60 C23,66 23,76 26,84 C29,84 32,80 33,73 C33,66 31,61 26,60 Z",
        "forearms": "M25,87 C21,94 20,104 22,112 L27,112 C30,104 31,95 30,87 Z",
        "obliques": "M41,70 C38,80 39,96 43,110 L48,110 L48,72 Z",
        "abs": "M50,71 L58,71 L58,82 L50,82 Z M50,84 L58,84 L58,95 L50,95 Z M50,97 L58,97 L58,110 L50,110 Z",
        "quads": "M43,118 C38,134 39,160 44,180 L53,180 C56,162 57,140 56,124 C52,120 47,118 43,118 Z",
        "adductors": "M57,124 C58,136 58,148 55,160 C53,150 54,136 57,124 Z",
        "calves": "M44,188 C41,198 42,212 45,224 L51,224 C53,212 53,198 51,188 Z",
    ]

    private static let back: [String: String] = [
        "traps": "M180,34 L166,44 L172,52 L180,62 Z",
        "shoulders": "M161,43 C153,43 147,48 146,57 C150,57 155,55 161,51 Z",
        "upperBack": "M180,62 L172,52 L163,54 L165,72 L180,76 Z",
        "lats": "M163,56 C157,62 156,78 160,96 L172,104 L172,80 L165,74 Z",
        "triceps": "M146,60 C143,66 143,76 146,84 C149,84 152,80 153,73 C153,66 151,61 146,60 Z",
        "forearms": "M145,87 C141,94 140,104 142,112 L147,112 C150,104 151,95 150,87 Z",
        "lowerBack": "M174,82 L180,80 L180,110 L174,108 Z",
        "glutes": "M179,114 C170,113 163,118 163,128 C164,136 172,139 179,136 Z",
        "hamstrings": "M163,140 C160,154 161,168 165,182 L174,182 C177,168 178,152 177,140 Z",
        "calves": "M164,188 C160,198 161,212 165,224 L172,224 C174,212 174,198 171,188 Z",
    ]

    private static let frontBaseData = "M55,34 L60,34 L60,42 L55,42 Z M21,114 C19,120 21,126 25,126 C28,124 28,118 27,114 Z M43,182 L53,182 L52,187 L44,187 Z M44,226 L52,226 L54,234 L42,234 Z"

    /// Every muscle on both figures, both sides, as one path per id.
    static let muscles: [(String, Path)] = {
        var paths: [String: Path] = [:]
        for (shapes, axis) in [(front, 60.0), (back, 180.0)] {
            for (id, data) in shapes {
                var path = paths[id] ?? Path()
                path.addPath(parse(data))
                path.addPath(parse(data, mirroredAt: axis))
                paths[id] = path
            }
        }
        return paths.sorted { $0.key < $1.key }
    }()

    static let frontBase: Path = {
        var path = parse(frontBaseData)
        path.addPath(parse(frontBaseData, mirroredAt: 60))
        return path
    }()

    /// The front's silhouette parts, mirrored onto the back figure (as the website does).
    static let backBase: Path = {
        var path = parse(frontBaseData, mirroredAt: 60).applying(CGAffineTransform(translationX: 120, y: 0))
        path.addPath(path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 360, ty: 0)))
        return path
    }()

    /// "upperBack" → "Upper back".
    static func name(_ id: String) -> String {
        let spaced = id.map { $0.isUppercase ? " \($0.lowercased())" : String($0) }.joined()
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    /// The SVG path subset the figure uses: absolute M, L, C and Z.
    static func parse(_ data: String, mirroredAt axis: Double? = nil) -> Path {
        let tokens = data.split(whereSeparator: { $0 == " " })
        var path = Path()
        var command: Character = "M"
        var points: [CGPoint] = []
        func point(_ token: Substring) -> CGPoint? {
            let parts = token.split(separator: ",").compactMap { Double($0) }
            guard parts.count == 2 else { return nil }
            return CGPoint(x: axis.map { 2 * $0 - parts[0] } ?? parts[0], y: parts[1])
        }
        for token in tokens {
            var token = token
            if let first = token.first, first.isLetter {
                command = first
                if command == "Z" { path.closeSubpath(); continue }
                token = token.dropFirst()
                if token.isEmpty { continue }
            }
            guard let p = point(token) else { continue }
            switch command {
            case "M": path.move(to: p)
            case "L": path.addLine(to: p)
            case "C":
                points.append(p)
                if points.count == 3 {
                    path.addCurve(to: points[2], control1: points[0], control2: points[1])
                    points.removeAll()
                }
            default: break
            }
        }
        return path
    }
}
