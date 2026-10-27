import Foundation

/// The coach's answer: always `{ content, suggestions, source }`.
struct CoachReply: Decodable, Equatable {
    let content: String
    let suggestions: [String]
    /// "groq", "ollama", "readiness", ... or "fallback" when no model answered.
    let source: String

    enum CodingKeys: String, CodingKey { case content, suggestions, source }

    init(content: String, suggestions: [String], source: String) {
        self.content = content
        self.suggestions = suggestions
        self.source = source
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        content = try container.decode(String.self, forKey: .content)
        suggestions = try container.decodeIfPresent([String].self, forKey: .suggestions) ?? []
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? "unknown"
    }
}

private struct ConversationsResponse: Decodable {
    let conversations: [Conversation]
}

extension APIClient {
    /// The latest 40 messages go along, so the coach knows the conversation. The token lets it
    /// read the user's own logs.
    func askCoach(_ message: String, userName: String, history: [Conversation.Message], token: String) async throws -> CoachReply {
        struct Turn: Encodable { let type: String; let content: String }
        struct Body: Encodable {
            let message: String
            let context: [String: String]
            let history: [Turn]
        }
        let turns = history.suffix(40).map { Turn(type: $0.role.rawValue, content: String($0.content.prefix(4000))) }
        let body = Body(message: message, context: ["userName": userName], history: turns)
        return try await send("POST", "api/ai/chat", body: body, token: token)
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
