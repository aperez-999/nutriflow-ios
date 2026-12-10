import Foundation

/// The coach's answer: `{ content, suggestions, source }`, and `remembered` when it saved
/// something the user told it.
struct CoachReply: Decodable, Equatable {
    let content: String
    let suggestions: [String]
    /// "groq", "ollama", "readiness", ... or "fallback" when no model answered.
    let source: String
    let remembered: String?
    let allowance: Allowance?

    enum CodingKeys: String, CodingKey { case content, suggestions, source, remembered, allowance }

    init(content: String, suggestions: [String], source: String, remembered: String? = nil, allowance: Allowance? = nil) {
        self.content = content
        self.suggestions = suggestions
        self.source = source
        self.remembered = remembered
        self.allowance = allowance
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        content = try container.decode(String.self, forKey: .content)
        suggestions = try container.decodeIfPresent([String].self, forKey: .suggestions) ?? []
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? "unknown"
        remembered = try container.decodeIfPresent(String.self, forKey: .remembered)
        allowance = try container.decodeIfPresent(Allowance.self, forKey: .allowance)
    }
}

/// What is left of today's free AI requests of one kind (30 coach messages, 15 estimates).
struct Allowance: Decodable, Equatable {
    let limit: Int
    let left: Int

    /// Only worth mentioning when it is running low.
    var isLow: Bool { left <= 5 }
}

/// What the app tells the coach besides the message: the user's time zone, so "today"
/// is their day, and the verdict on their screen, so the coach talks about the same one.
struct CoachContext: Encodable, Equatable {
    struct Verdict: Encodable, Equatable {
        let level: Readiness.Level
        let score: Int
    }

    var userName: String
    var timeZone = TimeZone.current.identifier
    var verdict: Verdict?
    /// What Patterns found in their logs, and the two weeks they're trying, so the coach can
    /// talk about them.
    var patterns: [String] = []
    var experiment: String?
}

/// Something the coach saved from a chat. The person can delete it.
struct CoachNote: Decodable, Identifiable, Equatable {
    let id: String
    let text: String

    enum CodingKeys: String, CodingKey { case id = "_id", text }
}

private struct ConversationsResponse: Decodable {
    let conversations: [Conversation]
}

extension APIClient {
    /// The latest 40 messages go along, so the coach knows the conversation. The token lets it
    /// read the user's own account.
    func askCoach(_ message: String, context: CoachContext, history: [Conversation.Message], token: String) async throws -> CoachReply {
        struct Turn: Encodable { let type: String; let content: String }
        struct Body: Encodable {
            let message: String
            let context: CoachContext
            let history: [Turn]
        }
        let turns = history.suffix(40).map { Turn(type: $0.role.rawValue, content: String($0.content.prefix(4000))) }
        return try await send("POST", "api/ai/chat", body: Body(message: message, context: context, history: turns), token: token)
    }

    /// Newest first.
    func coachNotes(token: String) async throws -> [CoachNote] {
        try await send("GET", "api/auth/me/notes", token: token)
    }

    func deleteCoachNote(id: String, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/auth/me/notes/\(id)", token: token)
    }

    /// Most recent first.
    func conversations(token: String) async throws -> [Conversation] {
        let response: ConversationsResponse = try await send("GET", "api/chat/conversations", token: token)
        return response.conversations
    }

    func saveConversation(_ conversation: Conversation, token: String) async throws {
        struct Body: Encodable {
            let title: String
            let updatedAt: Date
            let messages: [Conversation.Message]
        }
        let body = Body(title: conversation.title, updatedAt: conversation.updatedAt, messages: Array(conversation.messages.suffix(100)))
        let _: EmptyResponse = try await send("PUT", "api/chat/conversations/\(conversation.id)", body: body, token: token)
    }

    func deleteConversation(id: String, token: String) async throws {
        let _: EmptyResponse = try await send("DELETE", "api/chat/conversations/\(id)", token: token)
    }
}
