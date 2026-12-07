import Foundation

/// A conversation with the coach, kept on the account (the website's format), so it continues
/// on any device.
struct Conversation: Codable, Identifiable, Equatable {
    struct Message: Codable, Equatable, Identifiable {
        enum Role: String, Codable { case user, assistant }

        let role: Role
        let content: String
        var suggestions: [String]?
        let createdAt: Date

        var id: String { "\(role.rawValue)-\(createdAt.timeIntervalSince1970)" }
    }

    let id: String
    var title: String
    var updatedAt: Date
    var messages: [Message]

    static let newTitle = "New chat"

    /// An empty conversation, with an id in the website's format.
    static func new(now: Date = .now) -> Conversation {
        let suffix = String(UUID().uuidString.lowercased().prefix(6))
        return Conversation(id: "conversation-\(Int(now.timeIntervalSince1970 * 1000))-\(suffix)",
                            title: newTitle, updatedAt: now, messages: [])
    }

    /// The first thing the user asked, cut at a word under 40 characters (the website's rule).
    static func title(for messages: [Message]) -> String {
        guard let first = messages.first(where: { $0.role == .user })?.content.trimmingCharacters(in: .whitespacesAndNewlines),
              !first.isEmpty else { return newTitle }
        guard first.count > 40 else { return first }
        let cut = String(first.prefix(40))
        if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > 20 {
            return String(cut[..<space]).trimmingCharacters(in: .whitespaces) + "…"
        }
        return cut.trimmingCharacters(in: .whitespaces) + "…"
    }
}

/// The coach's quick actions: what the chips say, and what is actually sent (the website's
/// prompts, which tell the backend to build a plan or keep it short).
enum CoachAction {
    private static let labels = [
        "Generate Weekly Plan": "Plan my training week",
        "Create Meal Plan": "Make a meal plan",
        "Analyze My Progress": "How is my week going?",
        "How ready am I?": "How ready am I today?",
        "Nutrition Advice": "Nutrition advice",
        "Form Tips": "Form tips",
    ]

    private static let workoutPlanMarker = "[[RETURN_JSON_WORKOUT_PLAN]]"

    private static let prompts = [
        "Generate Weekly Plan": "Can you generate a weekly fitness plan for me based on my recent activity and fitness level? Include a short readable overview with headings for each workout day, and also include the machine-readable plan payload. \(workoutPlanMarker)",
        "Create Meal Plan": "Create a meal plan for today based on my recent activity and nutrition patterns: one line per meal for Breakfast, Lunch, Dinner and a Snack. Respond in plain language, not JSON.",
        "Analyze My Progress": "How is my week going? Give me the one thing that is working and the one thing to change, briefly. Respond in plain language, not JSON.",
        "How ready am I?": "Based on my recent workouts and nutrition, how ready am I for a harder training day today? Keep it short: my score, the main reason, and what to do today. Respond in plain language, not JSON.",
        "Nutrition Advice": "Give me the most useful nutrition change for me right now, based on my recent habits, briefly. Respond in plain language, not JSON.",
        "Form Tips": "Give me a few quick form tips for safer, more effective workouts. Respond in plain language, not JSON.",
        "Make the week easier": "Generate my weekly fitness plan again, but easier: lower intensity and fewer hard sessions than the last one. \(workoutPlanMarker)",
        "Make the sessions shorter": "Generate my weekly fitness plan again with shorter sessions, 30 minutes or less each. \(workoutPlanMarker)",
        "Make it higher in protein": "Create my meal plan again, higher in protein: at least 30 g of protein per main meal. One line per meal for Breakfast, Lunch, Dinner and a Snack. Respond in plain language, not JSON.",
        "Make it vegetarian": "Create my meal plan again, fully vegetarian. One line per meal for Breakfast, Lunch, Dinner and a Snack. Respond in plain language, not JSON.",
    ]

    /// What a chip shows.
    static func label(for suggestion: String) -> String { labels[suggestion] ?? suggestion }

    /// What is sent for a chip or typed text.
    static func prompt(for text: String) -> String { prompts[text] ?? text }

    static func isTrainingPlanRequest(_ prompt: String) -> Bool {
        prompt.localizedCaseInsensitiveContains(workoutPlanMarker)
    }

    static func isMealPlanRequest(_ prompt: String) -> Bool {
        !isTrainingPlanRequest(prompt) && prompt.localizedCaseInsensitiveContains("meal plan")
    }

    /// At most four, one per distinct label, leaving out any already asked in the conversation.
    static func chips(from suggestions: [String]?, asked: [String] = []) -> [String] {
        let key = { (text: String) in label(for: text).lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }
        var seen = Set(asked.map(key))
        return (suggestions ?? []).filter { seen.insert(key($0)).inserted }.prefix(4).map { $0 }
    }
}
