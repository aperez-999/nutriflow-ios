import Foundation
import Observation

/// Conversations with the coach. They live on the account: each one is saved after every
/// reply, so it continues on the website or another phone. Plans the coach builds are saved
/// to the Library.
@Observable
final class CoachStore {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    /// Most recent first. A new, empty conversation is only on this phone until it has a message.
    private(set) var conversations: [Conversation] = [] {
        didSet { cache?.save(conversations.filter { !$0.messages.isEmpty }, "conversations") }
    }
    private(set) var activeID: String?
    /// The conversation waiting for a reply, if any.
    private(set) var awaitingReplyIn: String?
    /// What the coach saved from the last message, shown under its reply until the next one.
    private(set) var remembered: (conversationID: String, text: String)?
    /// Today's coach messages left, as of the last reply.
    private(set) var allowance: Allowance?

    private let session: SessionStore
    private let library: LibraryStore
    private let cache: DiskCache?
    private let clock: () -> Date

    /// With a cache, opens on the last conversations loaded.
    init(session: SessionStore, library: LibraryStore, cache: DiskCache? = nil, clock: @escaping () -> Date = { .now }) {
        self.session = session
        self.library = library
        self.cache = cache
        self.clock = clock
        if let cache, let saved = cache.load([Conversation].self, "conversations") {
            conversations = saved
            activeID = saved.first?.id
            if saved.isEmpty { startNew() }
            phase = .loaded
        }
    }

    var active: Conversation? {
        conversations.first { $0.id == activeID }
    }

    var isAwaitingReply: Bool { awaitingReplyIn != nil && awaitingReplyIn == activeID }

    func load() async {
        if phase != .loaded { phase = .loading }
        do {
            let saved = try await session.authorized { try await $0.conversations(token: $1) }
            // Keep a new conversation started on this phone; take everything else from the account.
            let unsaved = conversations.filter { $0.messages.isEmpty }
            conversations = unsaved + saved
            if active == nil {
                activeID = conversations.first?.id
            }
            if conversations.isEmpty { startNew() }
            phase = .loaded
        } catch {
            if phase != .loaded {
                phase = .failed((error as? APIError)?.message ?? APIError.genericMessage)
            }
        }
    }

    /// A question another tab asked the coach ("Plan my training week"); Coach sends it in a
    /// fresh conversation when it opens.
    var pendingAsk: String?

    /// Opens an empty conversation, reusing one that is already empty.
    func startNew() {
        if let empty = conversations.first(where: { $0.messages.isEmpty }) {
            activeID = empty.id
            return
        }
        let conversation = Conversation.new(now: clock())
        conversations.insert(conversation, at: 0)
        activeID = conversation.id
    }

    func open(_ conversation: Conversation) {
        activeID = conversation.id
    }

    func delete(_ conversation: Conversation) async throws {
        guard let index = conversations.firstIndex(where: { $0.id == conversation.id }) else { return }
        conversations.remove(at: index)
        if activeID == conversation.id { activeID = conversations.first?.id }
        if conversations.isEmpty { startNew() }
        guard !conversation.messages.isEmpty else { return }
        do {
            try await session.authorized { try await $0.deleteConversation(id: conversation.id, token: $1) }
        } catch {
            conversations.insert(conversation, at: min(index, conversations.count))
            throw error
        }
    }

    /// Sends typed text or a chip. Chips send the website's prompt but show their label.
    /// `verdict` is the one on Today, so the coach talks about the same day.
    func send(_ text: String, verdict: CoachContext.Verdict? = nil, patterns: [String] = [], experiment: String? = nil) async {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let id = activeID, awaitingReplyIn == nil else { return }
        let prompt = CoachAction.prompt(for: text)

        append(.init(role: .user, content: CoachAction.label(for: text), createdAt: clock()), to: id)
        awaitingReplyIn = id
        remembered = nil
        defer { awaitingReplyIn = nil }

        let history = conversations.first { $0.id == id }?.messages ?? []
        let context = CoachContext(userName: session.user?.username ?? "there", verdict: verdict,
                                   patterns: patterns, experiment: experiment)
        let reply: Conversation.Message
        do {
            let answer = try await session.authorized {
                try await $0.askCoach(prompt, context: context, history: history, token: $1)
            }
            reply = .init(role: .assistant, content: await content(for: answer, prompt: prompt),
                          suggestions: answer.suggestions, createdAt: clock())
            remembered = answer.remembered.map { (id, $0) }
            allowance = answer.allowance ?? allowance
        } catch {
            let message = (error as? APIError)?.message ?? APIError.genericMessage
            reply = .init(role: .assistant, content: "I couldn't answer just now. \(message)", createdAt: clock())
        }
        append(reply, to: id)

        // Saved after every reply; a failed save is retried with the next one (it sends it all).
        if let conversation = conversations.first(where: { $0.id == id }) {
            try? await session.authorized { try await $0.saveConversation(conversation, token: $1) }
        }
    }

    /// What to show for a reply. A plan is saved to the Library and summed up instead.
    private func content(for answer: CoachReply, prompt: String) async -> String {
        if CoachAction.isTrainingPlanRequest(prompt), let sessions = PlanParser.trainingSessions(in: answer.content) {
            let plan = SavedPlan.new(kind: .training, title: SavedPlan.trainingTitle(for: sessions), items: sessions, now: clock())
            if (try? await library.add(plan)) != nil {
                return PlanParser.trainingSummary(sessions)
            }
        }
        if CoachAction.isMealPlanRequest(prompt), let meals = PlanParser.mealPlan(in: answer.content, now: clock()) {
            let plan = SavedPlan.new(kind: .meal, title: meals.title, calories: meals.calories, items: meals.items, now: clock())
            if (try? await library.add(plan)) != nil {
                return answer.content + "\n\nIt is saved in your Library, where you can log each meal in one tap."
            }
        }
        return answer.content
    }

    private func append(_ message: Conversation.Message, to id: String) {
        guard let index = conversations.firstIndex(where: { $0.id == id }) else { return }
        conversations[index].messages.append(message)
        conversations[index].updatedAt = message.createdAt
        conversations[index].title = Conversation.title(for: conversations[index].messages)
        // The conversation just used moves to the top.
        let conversation = conversations.remove(at: index)
        conversations.insert(conversation, at: 0)
    }
}
