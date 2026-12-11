import SwiftUI

/// Coach: a conversation that knows your logs. The same conversations as on the website.
/// Dictation works from the keyboard's microphone.
struct CoachView: View {
    @Environment(CoachStore.self) private var store
    @Environment(TodayStore.self) private var today
    let user: User

    @State private var draft = ""
    @State private var showingConversations = false
    @State private var errorMessage: String?
    @State private var confirmingDelete = false
    @FocusState private var composerFocused: Bool

    var body: some View {
        NavigationStack {
            Group {
                switch store.phase {
                case .loading where store.conversations.isEmpty:
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                case .failed(let message) where store.conversations.isEmpty:
                    VStack(alignment: .leading, spacing: 16) {
                        ErrorNote(message: message)
                        Button("Try again") { Task { await store.load() } }
                            .buttonStyle(InkButtonStyle())
                    }
                    .padding(Space.page)
                    .frame(maxHeight: .infinity, alignment: .top)
                default:
                    thread
                }
            }
            .themedBackground()
            .navigationTitle(store.active?.title ?? "Coach")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Conversations", systemImage: "list.bullet") { showingConversations = true }
                        .tint(.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New chat", systemImage: "square.and.pencil") {
                        store.startNew()
                        composerFocused = true
                    }
                    .tint(.ink)
                    .disabled(store.isAwaitingReply)
                }
            }
            .toolbarTitleMenu {
                if let active = store.active, !active.messages.isEmpty {
                    Button("Delete chat", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                }
            }
            .confirmationDialog("Delete this chat?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { deleteActive() }
            }
            .sheet(isPresented: $showingConversations) {
                ConversationsSheet()
            }
        }
    }

    /// What to start with, from how today is going: the plan once checked in, the protein still
    /// to eat later in the day, and the week once there's a week to read.
    private var starters: [Starter] {
        guard today.phase == .loaded else { return Starter.usual }
        let summary = today.summary(goals: user.goals)
        let hour = Calendar.current.component(.hour, from: .now)
        let proteinLeft = Int((Double(user.goals.dailyProtein) - summary.protein).rounded())
        var list: [Starter] = []
        if let plan = today.dayPlan(goals: user.goals) {
            list.append(Starter(action: "Walk me through today: \(plan.session.lowercased()). What exactly should I do?",
                                flow: .train, title: "Walk me through today’s \(plan.session.lowercased())"))
        } else {
            list.append(Starter(action: "How ready am I?", flow: .recover, title: "How ready am I today?"))
        }
        if hour >= 11 && proteinLeft >= 30 {
            list.append(Starter(action: "I still need \(proteinLeft) g of protein today. What could I eat?",
                                flow: .fuel, title: "Ideas for my last \(proteinLeft) g of protein"))
        } else {
            list.append(Starter(action: "Create Meal Plan", flow: .fuel, title: "Make a meal plan"))
        }
        list.append(Starter(action: "Generate Weekly Plan", flow: .train, title: "Plan my training week"))
        let daysLogged = Set(today.meals.map { DayKey($0.date) }).count
        if daysLogged >= 3 {
            list.append(Starter(action: "Analyze My Progress", flow: nil, title: "How is my week going?"))
        }
        return list
    }

    private func deleteActive() {
        guard let active = store.active else { return }
        Task {
            do {
                try await store.delete(active)
                Toaster.shared.show("Chat deleted", systemImage: "trash")
            } catch {
                Toaster.shared.show("Couldn’t delete. Try again.", systemImage: "exclamationmark.circle.fill")
            }
        }
    }

    // MARK: Thread

    private var thread: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 28) {
                    if let conversation = store.active, !conversation.messages.isEmpty {
                        ForEach(conversation.messages) { message in
                            MessageView(message: message)
                                .id(message.id)
                                .transition(.nfArrive)
                        }
                        if store.isAwaitingReply {
                            ThinkingIndicator().transition(.nfArrive)
                        } else if let last = conversation.messages.last, last.role == .assistant {
                            if let remembered = store.remembered, remembered.conversationID == conversation.id {
                                RememberedNote(text: remembered.text).transition(.nfArrive)
                            }
                            FollowUps(suggestions: CoachAction.chips(from: last.suggestions,
                                                                     asked: conversation.messages.filter { $0.role == .user }.map(\.content)),
                                      onPick: send)
                        }
                    } else {
                        Starters(starters: starters, onPick: send)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, Space.page)
                .padding(.top, 20)
                .padding(.bottom, 12)
                .animation(.nfBase, value: store.active?.messages.count)
                .animation(.nfBase, value: store.isAwaitingReply)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: store.active?.messages.count) {
                // A reply opens at its first line, so it reads from the top; anything else
                // (a question just sent) goes to the bottom, where the reply will appear.
                withAnimation(.nfExpand) {
                    if let last = store.active?.messages.last, last.role == .assistant {
                        proxy.scrollTo(last.id, anchor: .top)
                    } else {
                        proxy.scrollTo("bottom", anchor: .bottom)
                    }
                }
            }
            .onChange(of: store.activeID) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
            .pinnedBottomBar { composer }
            .onChange(of: store.pendingAsk, initial: true) { _, ask in
                guard let ask else { return }
                store.pendingAsk = nil
                store.startNew()
                send(ask)
            }
        }
    }

    private var composer: some View {
        VStack(spacing: 6) {
            if let allowance = store.allowance, allowance.isLow {
                Text(allowance.left == 0 ? "That was today’s last coach message. More tomorrow."
                     : "\(allowance.left) coach \(allowance.left == 1 ? "message" : "messages") left today")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("allowanceNote")
            }
            composerField
        }
        .padding(.top, 4)
    }

    private var composerField: some View {
        HStack(alignment: .bottom, spacing: 10) {
            TextField("Message", text: $draft, prompt: .placeholder("Message"), axis: .vertical)
                .nfFont(.body)
                .lineLimit(1...5)
                .focused($composerFocused)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(.themeSurface, in: .rect(cornerRadius: 22))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(composerFocused ? Color.borderStrong : Color.border))
                .accessibilityIdentifier("composer")
            Button {
                send(draft)
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .bold))
                    .frame(width: 44, height: 44)
                    .accentFill(.circle)
            }
            .buttonStyle(PressableStyle())
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isAwaitingReply)
            .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isAwaitingReply ? 0.35 : 1)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal, Space.page)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .animation(.nfFast, value: composerFocused)
    }

    private func send(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        draft = ""
        // The keyboard goes, so the reply has the screen.
        composerFocused = false
        // The verdict on Today, once Today has loaded, so the coach talks about the same day.
        let readiness = today.phase == .loaded ? today.summary(goals: user.goals).readiness : nil
        // What Patterns shows, worked out from the same logs.
        let targets = FuelTargets(goals: user.goals)
        let days = DayFacts.days(meals: today.meals, workouts: today.workouts, checkIns: today.checkIns, today: today.today)
        let patterns = Pattern.find(in: days, targets: targets).map { "\($0.headline). \($0.detail)" }
        let experiment = Experiment(stored: UserDefaults.standard.string(forKey: Experiment.storageKey) ?? "")
            .map { $0.progress(days: days, targets: targets, today: today.today) }
        Task {
            await store.send(text, verdict: readiness.map { .init(level: $0.level, score: $0.score) },
                             patterns: patterns, experiment: experiment)
        }
    }
}

/// "Your coach will remember: Lactose intolerant." Every note is listed (and can be deleted)
/// in Me, under Your coach.
private struct RememberedNote: View {
    let text: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("Your coach will remember")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Text(text)
                    .nfFont(.label)
                    .foregroundStyle(.ink)
            }
        } icon: {
            Image(systemName: "bookmark.fill")
                .font(.footnote)
                .foregroundStyle(Flow.recover.solid)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(.surfaceMuted, in: .rect(cornerRadius: Radius.control))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rememberedNote")
    }
}

// MARK: - Messages

private struct MessageView: View {
    let message: Conversation.Message

    var body: some View {
        switch message.role {
        case .user:
            Text(message.content)
                .nfFont(.body)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .accentFill(.rect(cornerRadius: 18))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
                .textSelection(.enabled)
        case .assistant:
            HStack(alignment: .top, spacing: 10) {
                LogoMark(size: 18)
                    .padding(.top, 3)
                ChatText(content: message.content)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The coach's replies use a little Markdown: bold, bullets, numbered lists and headings.
struct ChatText: View {
    let content: String

    private enum Block {
        case paragraph(AttributedString)
        case bullet(String, AttributedString)
        case heading(AttributedString)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .paragraph(let text):
                    Text(text).nfFont(.body).foregroundStyle(.ink).lineSpacing(3)
                case .heading(let text):
                    Text(text).nfFont(.headline).foregroundStyle(.ink).padding(.top, 4)
                case .bullet(let marker, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(marker).nfFont(.body).foregroundStyle(.inkMuted)
                        Text(text).nfFont(.body).foregroundStyle(.ink).lineSpacing(3)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var blocks: [Block] {
        content.split(separator: "\n", omittingEmptySubsequences: true).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }) { return nil }
            if let match = line.wholeMatch(of: /#{1,4}\s+(.+)/) {
                return .heading(inline(String(match.output.1)))
            }
            if let match = line.wholeMatch(of: /[-*•]\s+(.+)/) {
                return .bullet("•", inline(String(match.output.1)))
            }
            if let match = line.wholeMatch(of: /(\d+)[.)]\s+(.+)/) {
                return .bullet("\(match.output.1).", inline(String(match.output.2)))
            }
            return .paragraph(inline(line))
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// While the coach answers, the logo's three bars fill in turn (as on the website).
private struct ThinkingIndicator: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            TimelineView(.animation(paused: reduceMotion)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.2) / 1.2
                VStack(alignment: .leading, spacing: 2) {
                    bar(.fuel, width: 18, lit: phase < 0.4)
                    bar(.train, width: 13, lit: phase >= 0.33 && phase < 0.73)
                    bar(.recover, width: 15, lit: phase >= 0.66)
                }
                .frame(width: 18, height: 18, alignment: .leading)
            }
            Text("Coach is thinking")
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
        }
        .accessibilityElement(children: .combine)
    }

    private func bar(_ flow: Flow, width: CGFloat, lit: Bool) -> some View {
        RoundedRectangle(cornerRadius: 1.5)
            .fill(flow.solid.opacity(lit || reduceMotion ? 1 : 0.25))
            .frame(width: width, height: 4.5)
            .animation(.nfFast, value: lit)
    }
}

/// Up to four ways to continue, under the latest reply. They wrap onto new lines, so a long
/// one is never cut off.
private struct FollowUps: View {
    let suggestions: [String]
    let onPick: (String) -> Void

    var body: some View {
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Keep going")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                FlowLayout(spacing: 8) {
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button { onPick(suggestion) } label: {
                            Text(CoachAction.label(for: suggestion))
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.leading)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(.themeSurface, in: .capsule)
                        }
                        .buttonStyle(PressableStyle())
                    }
                }
            }
            .padding(.leading, 28)
        }
    }
}

/// An empty conversation starts from four points, each tied to the flow it works on.
/// One way to start a chat: what is sent, and what the row says.
private struct Starter: Identifiable {
    let action: String
    let flow: Flow?
    let title: String
    var id: String { action }

    static let usual = [
        Starter(action: "How ready am I?", flow: .recover, title: "How ready am I today?"),
        Starter(action: "Create Meal Plan", flow: .fuel, title: "Make a meal plan"),
        Starter(action: "Generate Weekly Plan", flow: .train, title: "Plan my training week"),
    ]
}

private struct Starters: View {
    let starters: [Starter]
    let onPick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Ask your coach")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                Text("It reads what you log, and asks when it needs more")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
            }
            SettingsSection(title: "Start with") {
                ForEach(Array(starters.enumerated()), id: \.element.id) { index, starter in
                    if index > 0 { RowDivider() }
                    Button { onPick(starter.action) } label: {
                        HStack(spacing: 14) {
                            Circle()
                                .fill(starter.flow?.solid ?? Color.ink)
                                .frame(width: 8, height: 8)
                            Text(starter.title)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                                .multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "arrow.up.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.inkMuted)
                        }
                        .padding(.vertical, 16)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(starter.title)
                }
            }
        }
        .padding(.top, 12)
    }
}

// MARK: - Conversations

private struct ConversationsSheet: View {
    @Environment(CoachStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                if let errorMessage {
                    Text(errorMessage).nfFont(.label).foregroundStyle(.danger)
                }
                ForEach(store.conversations) { conversation in
                    Button {
                        store.open(conversation)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(conversation.title)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                                .lineLimit(1)
                            Text(conversation.messages.isEmpty
                                 ? "No messages yet"
                                 : conversation.updatedAt.formatted(.relative(presentation: .named)).capitalized)
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(Rectangle().fill(conversation.id == store.activeID ? AnyShapeStyle(Color.surfaceMuted) : AnyShapeStyle(.themeSurface)))
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(conversation) }
                    }
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(conversation) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .themedBackground()
            .navigationTitle("Conversations")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("New chat", systemImage: "square.and.pencil") {
                        store.startNew()
                        dismiss()
                    }
                    .tint(.ink)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.tint(.ink)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func delete(_ conversation: Conversation) {
        errorMessage = nil
        Task {
            do {
                try await store.delete(conversation)
                Toaster.shared.show("Chat deleted", systemImage: "trash")
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}
