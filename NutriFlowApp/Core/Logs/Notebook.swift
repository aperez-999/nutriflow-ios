import Foundation

/// A workout written the way people write it on paper, one exercise a line:
///
///     Push
///     Bench 135 x 8, 8, 6
///     Incline DB 50 x 10, 10, 8
///     Dips bw x 12, 10
///     Plank 3 x 45s
///     Bike 15 min
///
/// `read` turns that into exercises and sets as it is typed. A line it can't read is kept as
/// it is and left for the coach (`unread`); `text` writes a saved workout back the same way.
enum Notebook {
    struct Line: Equatable {
        let text: String
        /// Nil when the line couldn't be read.
        let exercise: Workout.Exercise?
    }

    struct Page: Equatable {
        /// The first line when it names the session ("Push", "Legs and core").
        var title: String?
        /// A line that only gives the time ("60 min", "took 1 h 10").
        var minutes: Double?
        /// A line that only gives the calories ("250 kcal"), used in place of an estimate.
        var calories: Double?
        var lines: [Line] = []

        var exercises: [Workout.Exercise] { lines.compactMap(\.exercise) }
        var unread: [String] { lines.filter { $0.exercise == nil }.map(\.text) }
        var setCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
        var isEmpty: Bool { lines.isEmpty }

        /// Only timed work, like a run or a ride.
        var isCardio: Bool {
            !exercises.isEmpty && exercises.allSatisfy { $0.sets.allSatisfy { $0.reps == nil } }
        }

        /// The time given, else the timed work plus about two and a half minutes a set,
        /// rounded to five.
        var duration: Double {
            if let minutes { return minutes }
            let timed = exercises.flatMap(\.sets).compactMap(\.seconds).reduce(0, +) / 60
            let lifted = Double(exercises.flatMap(\.sets).filter { $0.reps != nil }.count) * 2.5
            let total = timed + lifted
            return total > 0 ? max(5, (total / 5).rounded() * 5) : 0
        }
    }

    // MARK: Reading

    /// Reads a page. Weights without a unit are in pounds when `us`, else kilograms; every
    /// weight read is stored in kilograms. Names are matched to `known` (the user's own first,
    /// then the library) so "bench" is saved as "Bench Press".
    static func read(_ text: String, us: Bool, known: [String] = []) -> Page {
        var page = Page()
        let rows = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        for (index, row) in rows.enumerated() {
            if index == 0, !row.contains(where: \.isNumber) {
                page.title = row
                continue
            }
            if page.minutes == nil, let minutes = timeOnly(row) {
                page.minutes = minutes
                continue
            }
            if page.calories == nil, let calories = caloriesOnly(row) {
                page.calories = calories
                continue
            }
            let read = exercise(row, us: us, known: known)
            // A first line with a number but no sets still names the session: "Day 3 push".
            if index == 0, read == nil {
                page.title = row
                continue
            }
            page.lines.append(Line(text: row, exercise: read))
        }
        return page
    }

    /// One line as an exercise, or nil when it has no name or no set to read.
    static func exercise(_ row: String, us: Bool, known: [String] = []) -> Workout.Exercise? {
        let tokens = tokenize(row)
        guard let start = tokens.firstIndex(where: { Double($0) != nil || $0 == "bw" || $0 == "bodyweight" || $0 == "@" }) else { return nil }
        let name = name(tokens[..<start].joined(separator: " "), known: known)
        guard !name.isEmpty else { return nil }
        let sets = sets(Array(tokens[start...]), us: us)
        return sets.isEmpty ? nil : Workout.Exercise(name: name, sets: sets)
    }

    // MARK: Writing

    /// A saved workout as the page to edit it on. Its time is written out unless the sets
    /// already add up to it, so a workout without sets still has a line to change.
    static func text(editing workout: Workout, us: Bool) -> String {
        let text = text(name: workout.workoutName, exercises: workout.exercises ?? [], us: us)
        let minutes = workout.duration.rounded()
        guard minutes > 0, read(text, us: us).duration != minutes else { return text }
        return [text, "\(Int(minutes)) min"].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Exercises as notebook text, to repeat a session or show one.
    static func text(name: String?, exercises: [Workout.Exercise], us: Bool) -> String {
        var rows = [String]()
        if let name, !name.isEmpty { rows.append(name) }
        rows += exercises.map { line($0, us: us) }
        return rows.joined(separator: "\n")
    }

    /// "Bench Press 135 x 8, 8, 6": runs at the same weight share it.
    static func line(_ exercise: Workout.Exercise, us: Bool) -> String {
        "\(exercise.name) \(setsText(exercise.sets, us: us))"
    }

    /// "135 x 8, 8, 145 x 5", "bw x 12, 10", "3 x 45s", "30 min".
    static func setsText(_ sets: [Workout.Exercise.Set], us: Bool) -> String {
        if sets.count == 1, let seconds = sets[0].seconds, sets[0].reps == nil, seconds >= 120 {
            return "\(Int((seconds / 60).rounded())) min"
        }
        if sets.allSatisfy({ $0.reps == nil }), let first = sets.first?.seconds, sets.allSatisfy({ $0.seconds == first }) {
            return sets.count == 1 ? "\(Int(first))s" : "\(sets.count) x \(Int(first))s"
        }
        var groups: [(weight: String, reps: [String])] = []
        for set in sets {
            let weight = set.weightKg.map { WeightUnit.shown($0, us: us).fieldText } ?? "bw"
            let reps = set.reps.map { "\(Int($0))" } ?? set.seconds.map { "\(Int($0))s" } ?? ""
            if let last = groups.last, last.weight == weight {
                groups[groups.count - 1].reps.append(reps)
            } else {
                groups.append((weight, [reps]))
            }
        }
        return groups.map { "\($0.weight) x \($0.reps.joined(separator: ", "))" }.joined(separator: ", ")
    }

    // MARK: Calories for timed work

    /// Compendium MET values for the cardio people log most, by a word in the name.
    static func met(for name: String) -> Double {
        let name = name.lowercased()
        let table: [(String, Double)] = [
            ("sprint", 12), ("run", 9.8), ("jog", 7), ("row", 7), ("swim", 7), ("bike", 7), ("cycl", 7),
            ("spin", 8.5), ("stair", 9), ("elliptical", 5), ("hike", 6), ("walk", 4.3), ("rope", 11),
            ("yoga", 2.5), ("stretch", 2.3), ("plank", 3.8),
        ]
        return table.first { name.contains($0.0) }?.1 ?? 5
    }

    // MARK: Parts

    private static let abbreviations: [String: String] = [
        "db": "dumbbell", "dbs": "dumbbell", "bb": "barbell", "kb": "kettlebell", "ohp": "overhead press",
        "rdl": "romanian deadlift", "rdls": "romanian deadlift", "bp": "bench press", "lat pulldown": "lat pulldown",
        "pullups": "pull-ups", "pull ups": "pull-ups", "chinups": "chin-ups", "pushups": "push-ups", "push ups": "push-ups",
        "ext": "extension", "incl": "incline",
    ]

    /// Splits "Bench 135lbs x8,8" into ["bench", "135", "lbs", "x", "8", ",", "8"].
    static func tokenize(_ row: String) -> [String] {
        let lowered = row.lowercased()
            .replacingOccurrences(of: "×", with: "x")
            .replacingOccurrences(of: "’", with: "'")
        var tokens: [String] = []
        var current = ""
        var kind = 0 // 1 number, 2 word
        func flush() { if !current.isEmpty { tokens.append(current) }; current = ""; kind = 0 }
        for character in lowered {
            if character.isNumber || (character == "." && kind == 1) {
                if kind != 1 { flush(); kind = 1 }
                current.append(character)
            } else if character.isLetter || character == "-" || character == "'" {
                if kind != 2 { flush(); kind = 2 }
                current.append(character)
            } else {
                flush()
                if [",", "@", "/", ":", "+"].contains(character) { tokens.append(String(character)) }
            }
        }
        flush()
        // "8x10" arrives as "8", "x", "10" and "x10" as "x10": split the x off a number.
        return tokens.flatMap { token -> [String] in
            if token.count > 1, token.hasPrefix("x"), token.dropFirst().allSatisfy(\.isNumber) { return ["x", String(token.dropFirst())] }
            return [token]
        }
    }

    /// The name as written, with shorthand spelled out, matched to a known name when one fits.
    static func name(_ written: String, known: [String]) -> String {
        var words = written.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return "" }
        for (short, long) in abbreviations.sorted(by: { $0.key.count > $1.key.count }) {
            words = words.replacingOccurrences(of: "\\b\(NSRegularExpression.escapedPattern(for: short))\\b", with: long,
                                               options: [.regularExpression, .caseInsensitive])
        }
        let lowered = words.lowercased()
        if let exact = known.first(where: { $0.lowercased() == lowered }) { return exact }
        // "bench" finds "Bench Press": every word written starts a word of the known name.
        let written = lowered.split(separator: " ")
        let matches = known.filter { candidate in
            let parts = candidate.lowercased().split(whereSeparator: { $0 == " " || $0 == "-" })
            return written.allSatisfy { word in parts.contains { $0.hasPrefix(word) } }
        }
        if let best = matches.min(by: { $0.count < $1.count }) { return best }
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    private static let weightUnits: Set<String> = ["kg", "kgs", "kilo", "kilos", "lb", "lbs", "pound", "pounds"]
    private static let secondUnits: Set<String> = ["s", "sec", "secs", "second", "seconds"]
    private static let minuteUnits: Set<String> = ["m", "min", "mins", "minute", "minutes"]
    private static let hourUnits: Set<String> = ["h", "hr", "hrs", "hour", "hours"]
    private static let distanceUnits: Set<String> = ["km", "k", "mi", "mile", "miles", "m."]

    /// The sets in the part of a line after the name.
    private static func sets(_ tokens: [String], us: Bool) -> [Workout.Exercise.Set] {
        // Only time: "30 min", "1 h 10", "45s", "3 x 45s", "5 km 28 min".
        let hasReps = tokens.contains("x") || tokens.contains("reps") || tokens.contains("rep")
        if let seconds = seconds(in: tokens) {
            let count = tokens.count >= 3 && tokens[1] == "x" ? Double(tokens[0]).map(Int.init) ?? 1 : 1
            if !hasReps || (tokens.count >= 3 && tokens[1] == "x" && secondUnits.union(minuteUnits).contains(tokens.last ?? "")) {
                return Array(repeating: Workout.Exercise.Set(seconds: seconds),
                             count: min(max(count, 1), 30))
            }
        }

        var result: [Workout.Exercise.Set] = []
        var weight: Double?
        var hasWeight = false
        for segment in tokens.split(separator: ",").map(Array.init) where !segment.isEmpty {
            var parts = segment.filter { $0 != "reps" && $0 != "rep" && $0 != "sets" && $0 != "set" }
            // "bw" or "bodyweight" stands for no weight.
            if parts.first == "bw" || parts.first == "bodyweight" {
                weight = nil; hasWeight = true; parts.removeFirst()
            }
            // A weight after "@" or at the end, like "3x8 @ 135" or "3x8 135 lb".
            var trailing: Double?
            if let at = parts.firstIndex(of: "@") {
                trailing = number(Array(parts[(at + 1)...]), us: us)
                parts = Array(parts[..<at])
            }
            guard let x = parts.firstIndex(of: "x") else {
                // A bare number carries on at the weight before it: the 8s in "135 x 8, 8".
                if parts.count == 1, let reps = Double(parts[0]), hasWeight {
                    result.append(.init(weightKg: weight, reps: reps))
                } else if let reps = Double(parts.first ?? ""), parts.dropFirst().allSatisfy({ $0 == "reps" }), hasWeight {
                    result.append(.init(weightKg: weight, reps: reps))
                }
                continue
            }
            let before = Array(parts[..<x])
            let after = Array(parts[(x + 1)...])
            guard let reps = after.first.flatMap({ Double($0) }) else { continue }
            let rest = Array(after.dropFirst())
            if trailing == nil, !rest.isEmpty { trailing = number(rest, us: us) }

            let numbers = before.compactMap(Double.init)
            let hasUnit = before.contains { weightUnits.contains($0) }
            if numbers.count >= 2 {
                // "135 3 x 8": a weight, then sets of reps.
                weight = convert(numbers[0], unit: before.first { weightUnits.contains($0) }, us: us); hasWeight = true
                result += Array(repeating: .init(weightKg: weight, reps: reps), count: min(Int(numbers[1]), 30))
            } else if let first = numbers.first, !hasUnit, first <= 10, first == first.rounded() {
                // "3 x 8": sets of reps, at a weight given after it or none.
                if let trailing { weight = trailing } else if !hasWeight { weight = nil }
                hasWeight = true
                result += Array(repeating: .init(weightKg: weight, reps: reps), count: Int(first))
            } else if let first = numbers.first {
                // "135 x 8": one set at a weight.
                weight = convert(first, unit: before.first { weightUnits.contains($0) }, us: us); hasWeight = true
                result.append(.init(weightKg: weight, reps: reps))
            } else if before.isEmpty, hasWeight {
                // "bw x 12".
                result.append(.init(weightKg: weight, reps: reps))
            }
        }
        return result.filter { ($0.reps ?? 0) > 0 && $0.reps! <= 500 }
    }

    /// "135", "135 lb", "60 kg" as kilograms.
    private static func number(_ tokens: [String], us: Bool) -> Double? {
        guard let value = tokens.first.flatMap(Double.init) else { return nil }
        return convert(value, unit: tokens.dropFirst().first { weightUnits.contains($0) }, us: us)
    }

    private static func convert(_ value: Double, unit: String?, us: Bool) -> Double? {
        guard value > 0, value < 1000 else { return nil }
        let pounds = unit.map { $0.hasPrefix("lb") || $0.hasPrefix("pound") } ?? us
        return WeightUnit.kilograms(from: value, us: pounds)
    }

    /// The time written in a line's numbers, in seconds; nil without a time unit.
    private static func seconds(in tokens: [String]) -> Double? {
        var total = 0.0
        var found = false
        for (index, token) in tokens.enumerated() {
            guard let value = Double(token), index + 1 < tokens.count else {
                // "1:30" reads as minutes and seconds.
                if token == ":", index > 0, index + 1 < tokens.count, let m = Double(tokens[index - 1]), let s = Double(tokens[index + 1]) {
                    total = m * 60 + s; found = true
                }
                continue
            }
            let unit = tokens[index + 1]
            if secondUnits.contains(unit) { total += value; found = true }
            else if minuteUnits.contains(unit) { total += value * 60; found = true }
            else if hourUnits.contains(unit) {
                total += value * 3600; found = true
                // "1 h 10" means ten more minutes.
                if index + 2 < tokens.count, let more = Double(tokens[index + 2]), index + 3 >= tokens.count || !secondUnits.contains(tokens[index + 3]) {
                    if index + 3 >= tokens.count { total += more * 60 }
                }
            }
        }
        return found && total > 0 ? total : nil
    }

    /// A line that only says what it burned: "250 kcal", "burned 1,200 calories".
    static func caloriesOnly(_ row: String) -> Double? {
        let tokens = tokenize(row.replacingOccurrences(of: ",", with: "")).filter { !["burned", "burnt", "about", "around"].contains($0) }
        guard tokens.count == 2, let calories = Double(tokens[0]), (1...5000).contains(calories),
              ["kcal", "kcals", "cal", "cals", "calorie", "calories"].contains(tokens[1]) else { return nil }
        return calories
    }

    /// A line that only says how long it took: "60 min", "took 1 h 10", "1h".
    static func timeOnly(_ row: String) -> Double? {
        let tokens = tokenize(row).filter { !["took", "total", "in", "about", "around", "for"].contains($0) }
        guard tokens.allSatisfy({ Double($0) != nil || minuteUnits.contains($0) || hourUnits.contains($0) || $0 == ":" }),
              let seconds = seconds(in: tokens) else { return nil }
        return (seconds / 60).rounded()
    }
}
