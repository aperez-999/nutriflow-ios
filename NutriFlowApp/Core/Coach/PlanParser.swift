import Foundation

/// Turns the coach's plan replies into saved plans, the same way the website does
/// (`AIFitnessChat/utils.js`), so plans made on either look the same on both.
enum PlanParser {
    // MARK: Training

    /// The sessions in a training-plan reply: a JSON array, usually in a ```json block after a
    /// readable overview. Models write loose JSON (ranges like 8-12, trailing commas), so it is
    /// cleaned up first. Nil when there is no usable plan.
    static func trainingSessions(in content: String) -> [PlanItem]? {
        var text = content.replacingOccurrences(of: "```json", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "```", with: "")
            .replacingOccurrences(of: "\u{2013}", with: "-")
            .replacingOccurrences(of: "\u{2014}", with: "-")
            .replacingOccurrences(of: "\u{2011}", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"), start < end {
            text = String(text[start...end])
        } else if text.hasPrefix("{"), text.hasSuffix("}") {
            text = "[\(text)]"
        } else {
            return nil
        }

        text = text
            .replacing(/,\s*([}\]])/) { "\($0.output.1)" }
            .replacing(/("reps"\s*:\s*)(\d+)\s*-\s*(\d+)/) { "\($0.output.1)\"\($0.output.2)-\($0.output.3)\"" }
            // Any other unquoted reps value, such as 30 seconds. The value can't start with a
            // quote or a space, or the spaces before an already quoted value would match.
            .replacing(/("reps"\s*:\s*)([^"\s,}\]][^,}\]]*?)(?=\s*[,}\]])/) { match in
                let value = match.output.2.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\"", with: "\\\"")
                return value == "null" ? "\(match.output.1)null" : "\(match.output.1)\"\(value)\""
            }
            .replacing(/("calories"\s*:\s*)(\d+)\s*-\s*(\d+)/) { "\($0.output.1)\"\($0.output.2)-\($0.output.3)\"" }
            .replacing(/("difficulty"\s*:\s*)(\d+)\s*\/\s*(\d+)/) { "\($0.output.1)\"\($0.output.2)/\($0.output.3)\"" }

        guard let data = text.data(using: .utf8),
              let sessions = try? JSONDecoder().decode([JSONValue].self, from: data),
              !sessions.isEmpty else { return nil }
        let items = sessions.enumerated().compactMap { index, value in
            value.object.map { normalizedSession($0, index: index) }
        }
        return items.isEmpty ? nil : items
    }

    private static func normalizedSession(_ raw: [String: JSONValue], index: Int) -> PlanItem {
        let title = [raw["title"], raw["name"], raw["day"]]
            .compactMap { $0?.string?.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? "Workout \(index + 1)"

        var focusAreas = raw["focusAreas"]?.array?.compactMap(\.string) ?? []
        if focusAreas.isEmpty, let text = raw["focusAreas"]?.string {
            focusAreas = text.split(whereSeparator: { $0 == "," || $0 == "/" }).map { $0.trimmingCharacters(in: .whitespaces) }
        }
        if focusAreas.isEmpty { focusAreas = ["General Fitness"] }

        let exercises: [JSONValue] = (raw["exercises"]?.array ?? []).compactMap { value in
            guard let exercise = value.object else { return nil }
            var fields: [String: JSONValue] = ["name": .string(exercise["name"]?.string ?? "Exercise")]
            if let sets = exercise["sets"], sets != .null { fields["sets"] = sets }
            for key in ["reps", "interval", "equipment", "difficulty"] {
                if let text = exercise[key]?.string { fields[key] = .string(text) }
            }
            return .object(fields)
        }

        var item = PlanItem(fields: raw)
        let intensity = item.intensity
        let description = raw["description"]?.string?.trimmingCharacters(in: .whitespaces)
        item.fields = [
            "title": .string(title),
            "duration": .number(raw["duration"]?.number ?? 45),
            "intensity": .string(intensity.rawValue),
            "focusAreas": .array(focusAreas.map(JSONValue.string)),
            "exercises": .array(exercises),
            "videoId": .string(videoURL(title: title, focusAreas: focusAreas)),
            "description": .string(description?.isEmpty == false ? description! : "Focus: \(focusAreas.joined(separator: ", "))"),
            "calories": .string(raw["calories"]?.string ?? "300-400"),
            "difficulty": .string(raw["difficulty"]?.string ?? "Intermediate"),
        ]
        return item
    }

    /// A demo video for the session's focus, as the website picks one.
    private static func videoURL(title: String, focusAreas: [String]) -> String {
        let text = ([title] + focusAreas).joined(separator: " ").lowercased()
        if text.contains(/upper|chest|shoulder|tricep|bicep|arms/) { return "https://www.youtube.com/watch?v=U0bhE67HuDY" }
        if text.contains(/lower|legs|glute|quad|hamstring|calf/) { return "https://www.youtube.com/watch?v=H6mRkx1x77k" }
        if text.contains(/cardio|hiit|interval|run|bike/) { return "https://www.youtube.com/watch?v=ml6cT4AZdqI" }
        if text.contains(/core|abs|plank|oblique/) { return "https://www.youtube.com/watch?v=AnYl6Nk9GOA" }
        if text.contains(/mobility|stretch|flexibility/) { return "https://www.youtube.com/watch?v=jj2AAH6jbHk" }
        return "https://www.youtube.com/watch?v=nxisr1AalNc"
    }

    /// The chat message for a saved training plan.
    static func trainingSummary(_ items: [PlanItem]) -> String {
        let minutes = items.reduce(0) { $0 + $1.minutes }
        let total = "\(items.count) session\(items.count == 1 ? "" : "s")\(minutes > 0 ? ", \(minutes) min in total" : "")"
        let lines = items.map { "- **\($0.title)**, \($0.minutes) min" }
        return ([ "Your week is ready: **\(total)**.", "" ] + lines + ["", "It is saved in your Library, where you can see each session and log it in one tap."])
            .joined(separator: "\n")
    }

    // MARK: Meals

    struct MealPlan: Equatable {
        let title: String
        let calories: Double?
        let items: [PlanItem]
    }

    /// The meals in a meal-plan reply: lines that start with Breakfast, Lunch, Dinner or Snack.
    static func mealPlan(in content: String, now: Date = .now) -> MealPlan? {
        let lines = content.replacingOccurrences(of: "```", with: "")
            .split(separator: "\n")
            .map { $0.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        let heading = /^(?:#{1,3}\s*)?(?:[-*•]|\d+[.)])?\s*(Breakfast|Lunch|Dinner|Snacks?)\s*:?\s*(.*)$/.ignoresCase()
        let section = /^(overview|next steps|wins|watchouts|recommendation|why|notes?)\b/.ignoresCase()

        var items: [PlanItem] = []
        var currentKind: String?
        var currentFood: [String] = []

        func flush() {
            let food = currentFood.joined(separator: " ")
                .replacing(/^[-•*\d.\s]+/, with: "")
                .replacing(/\s+/, with: " ")
                .trimmingCharacters(in: .whitespaces)
            if let kind = currentKind, !food.isEmpty {
                items.append(PlanItem(fields: ["mealType": .string(kind), "foodName": .string(food)]))
            }
        }

        for line in lines {
            if let match = line.wholeMatch(of: heading) {
                flush()
                let word = String(match.output.1).capitalized
                currentKind = word.hasPrefix("Snack") ? "Snack" : word
                let rest = String(match.output.2)
                currentFood = rest.isEmpty ? [] : [rest]
            } else if currentKind != nil {
                if line.firstMatch(of: section) != nil {
                    flush()
                    currentKind = nil
                    currentFood = []
                } else {
                    currentFood.append(line)
                }
            }
        }
        flush()
        guard !items.isEmpty else { return nil }

        let title = lines.first { $0.localizedCaseInsensitiveContains("meal plan") }
            ?? "Meal Plan \(now.formatted(date: .numeric, time: .omitted))"
        let calorieLine = lines.first { $0.firstMatch(of: /^(?:target|daily target|calorie target|calories)\s*:/.ignoresCase()) != nil }
        // "2,200" is one number (the website's parser reads it as 200).
        let calories = calorieLine?.replacingOccurrences(of: ",", with: "")
            .firstMatch(of: /(\d{3,4})/).flatMap { Double($0.output.1) }
        return MealPlan(title: title, calories: calories, items: items)
    }
}
