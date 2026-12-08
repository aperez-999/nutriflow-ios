import Foundation

/// A training or meal plan the coach built, saved on the account so the website sees it too.
/// Items keep every field the server sent (the website stores some the app doesn't show), and
/// the app only changes the ones it owns, such as marking an item logged.
struct SavedPlan: Codable, Identifiable, Equatable {
    enum Kind: String, Codable {
        case training, meal
    }

    let id: String
    let kind: Kind
    var title: String
    /// The meal plan's calorie target, when it has one.
    var calories: Double?
    var generatedAt: Date
    var items: [PlanItem]

    var completedCount: Int { items.filter(\.isCompleted).count }

    /// A new plan with an id in the website's format.
    static func new(kind: Kind, title: String, calories: Double? = nil, items: [PlanItem], now: Date = .now) -> SavedPlan {
        let prefix = kind == .training ? "plan" : "meal-plan"
        let suffix = String(UUID().uuidString.lowercased().prefix(6))
        let id = "\(prefix)-\(Int(now.timeIntervalSince1970 * 1000))-\(suffix)"
        return SavedPlan(id: id, kind: kind, title: title, calories: calories, generatedAt: now, items: items)
    }
}

/// One session of a training plan, or one meal of a meal plan.
struct PlanItem: Codable, Equatable {
    var fields: [String: JSONValue]

    init(fields: [String: JSONValue]) {
        self.fields = fields
    }

    init(from decoder: any Decoder) throws {
        fields = try decoder.singleValueContainer().decode([String: JSONValue].self)
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(fields)
    }

    var isCompleted: Bool { completedRecordId != nil }
    /// The meal or workout this was logged as.
    var completedRecordId: String? { fields["completedRecordId"]?.string }

    mutating func markCompleted(recordId: String, at date: Date = .now) {
        fields["completedRecordId"] = .string(recordId)
        fields["completedAt"] = .string(Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date))
    }

    // MARK: Training sessions

    var title: String { fields["title"]?.string ?? fields["foodName"]?.string ?? "Session" }
    var minutes: Int { fields["duration"]?.number.map { Int($0) } ?? 45 }
    var summary: String? { fields["description"]?.string }

    var intensity: Workout.Intensity {
        switch fields["intensity"]?.string?.lowercased() ?? "" {
        case let value where value.hasPrefix("high"): .high
        case let value where value.hasPrefix("low") || value == "n/a": .low
        default: .medium
        }
    }

    var focusAreas: [String] {
        fields["focusAreas"]?.array?.compactMap(\.string) ?? []
    }

    struct Exercise: Equatable {
        let name: String
        let detail: String?
    }

    var exercises: [Exercise] {
        (fields["exercises"]?.array ?? []).compactMap { value in
            guard let exercise = value.object else { return nil }
            let sets = exercise["sets"]?.string
            let reps = exercise["reps"]?.string
            let detail: String? = switch (sets, reps) {
            case let (sets?, reps?): "\(sets) × \(reps)"
            case let (nil, reps?): reps
            case let (sets?, nil): "\(sets) sets"
            default: nil
            }
            return Exercise(name: exercise["name"]?.string ?? "Exercise", detail: detail)
        }
    }

    /// The kind of session, from its words (the website's rule).
    var workoutKind: Workout.Kind {
        let text = ([title, summary ?? ""] + focusAreas).joined(separator: " ").lowercased()
        if text.contains(/cardio|run|bike|conditioning|interval|hiit/) { return .cardio }
        if text.contains(/mobility|stretch|flexibility|yoga|recovery/) { return .flexibility }
        if text.contains(/sport|soccer|basketball|tennis/) { return .sports }
        return .strength
    }

    /// Calories burned: the plan's number, the middle of its range, or 8 a minute.
    var caloriesBurned: Double {
        let numbers = (fields["calories"]?.string ?? "").matches(of: /\d+/).compactMap { Double($0.output) }
        guard !numbers.isEmpty else { return Double(minutes * 8) }
        return (numbers.reduce(0, +) / Double(numbers.count)).rounded()
    }

    // MARK: Meals

    var mealType: Meal.Kind {
        let value = fields["mealType"]?.string?.lowercased() ?? ""
        if value.hasPrefix("breakfast") { return .breakfast }
        if value.hasPrefix("lunch") { return .lunch }
        if value.hasPrefix("dinner") { return .dinner }
        return .snack
    }

    var foodName: String { fields["foodName"]?.string ?? title }

    /// A typical meal of this kind, for when the food can't be found (the website's numbers).
    var fallbackNutrition: Nutrition {
        switch mealType {
        case .breakfast: Nutrition(calories: 350, protein: 20, carbs: 35, fats: 12)
        case .lunch, .dinner: Nutrition(calories: 520, protein: 32, carbs: 45, fats: 18)
        default: Nutrition(calories: 200, protein: 10, carbs: 20, fats: 8)
        }
    }
}

extension SavedPlan {
    /// A training plan's title from its most common focus area, as the website names them.
    static func trainingTitle(for items: [PlanItem]) -> String {
        var counts: [String: Int] = [:]
        var order: [String] = []
        for area in items.flatMap(\.focusAreas) {
            let key = area.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            if counts[key] == nil { order.append(key) }
            counts[key, default: 0] += 1
        }
        if let top = order.max(by: { counts[$0]! < counts[$1]! || (counts[$0]! == counts[$1]! && order.firstIndex(of: $0)! > order.firstIndex(of: $1)!) }) {
            return top.prefix(1).uppercased() + top.dropFirst() + " week"
        }
        return items.isEmpty ? "Training plan" : "\(items.count)-session week"
    }
}
