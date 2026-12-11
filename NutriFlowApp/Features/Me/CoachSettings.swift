import SwiftUI

/// What the coach should know: the goal, how they eat, injuries, and anything else. Read
/// before every answer and plan, on the website too.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (User.About) async throws -> Void

    @State private var about: User.About
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(about: User.About, onSave: @escaping (User.About) async throws -> Void) {
        _about = State(initialValue: about)
        self.onSave = onSave
    }

    var body: some View {
        SheetScaffold(title: "About you", detail: "Your coach reads this before every answer.") {
            VStack(alignment: .leading, spacing: 22) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                ChipGroup(label: "Training for") {
                    ForEach(User.About.goals, id: \.self) { goal in
                        Chip(title: goal, isOn: about.goal == goal) {
                            about.goal = about.goal == goal ? nil : goal
                        }
                    }
                }

                ChipGroup(label: "How you eat") {
                    ForEach(User.About.diets, id: \.self) { diet in
                        Chip(title: diet, isOn: about.diet.contains(diet)) {
                            if let index = about.diet.firstIndex(of: diet) {
                                about.diet.remove(at: index)
                            } else {
                                about.diet.append(diet)
                            }
                        }
                    }
                }

                FormField(label: "Injuries or limits") {
                    TextField("Injuries or limits", text: $about.injuries, prompt: .placeholder("Left knee, no jumping"))
                        .accessibilityIdentifier("aboutInjuries")
                }
                .onChange(of: about.injuries) { _, text in about.injuries = String(text.prefix(200)) }

                FormField(label: "Anything else", hint: "Your schedule, foods you skip, equipment at home.") {
                    TextField("Anything else", text: $about.note, prompt: .placeholder("I train before work and hate oatmeal."), axis: .vertical)
                        .lineLimit(2...4)
                        .padding(.vertical, 12)
                        .accessibilityIdentifier("aboutNote")
                }
                .onChange(of: about.note) { _, text in about.note = String(text.prefix(300)) }
            }
            .haptic(.selection, trigger: about.diet)
            .haptic(.selection, trigger: about.goal)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving)
            .accessibilityIdentifier("saveAbout")
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        var trimmed = about
        trimmed.injuries = trimmed.injuries.trimmingCharacters(in: .whitespacesAndNewlines)
        trimmed.note = trimmed.note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await onSave(trimmed)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// What the coach saved from chats, newest first. Anything wrong (or private) can go.
struct CoachMemoryView: View {
    @Environment(SessionStore.self) private var session
    @State private var notes: [CoachNote]?
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                Text("What your coach remembers from chats. Swipe one away to make it forget.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 12, trailing: 20))
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                        .listRowBackground(Color.clear)
                }
            }
            Section {
                switch notes {
                case nil:
                    ProgressView().frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                case let notes? where notes.isEmpty:
                    Text("Nothing yet. Mention a diet, injury or schedule in a chat.")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                        .listRowBackground(Rectangle().fill(.themeSurface))
                case let notes?:
                    ForEach(notes) { note in
                        Text(note.text)
                            .nfFont(.body)
                            .foregroundStyle(.ink)
                            .listRowBackground(Rectangle().fill(.themeSurface))
                            .swipeActions {
                                Button("Forget", systemImage: "trash", role: .destructive) { forget(note) }
                            }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .themedBackground()
        .navigationTitle("What your coach remembers")
        .navigationBarTitleDisplayMode(.inline)
        .animation(.nfBase, value: notes)
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            notes = try await session.authorized { try await $0.coachNotes(token: $1) }
            errorMessage = nil
        } catch {
            notes = notes ?? []
            errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
        }
    }

    /// Gone at once, and back if the server refuses.
    private func forget(_ note: CoachNote) {
        guard let index = notes?.firstIndex(of: note) else { return }
        notes?.remove(at: index)
        Task {
            do {
                try await session.authorized { try await $0.deleteCoachNote(id: note.id, token: $1) }
            } catch {
                notes?.insert(note, at: min(index, notes?.count ?? 0))
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
        }
    }
}

/// A labelled set of chips that wrap.
private struct ChipGroup<Chips: View>: View {
    let label: String
    @ViewBuilder let chips: Chips

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .nfFont(.label)
                .foregroundStyle(.ink)
            FlowLayout(spacing: 8) { chips }
        }
    }
}

/// A chip that is on or off: filled with ink when on.
private struct Chip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .nfFont(.label)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .accentFill(.capsule, isOn: isOn)
                .overlay(Capsule().strokeBorder(isOn ? Color.clear : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.nfFast, value: isOn)
    }
}

/// How the coach talks and trains them. Anything left unpicked is the coach's call.
struct CoachStyleSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (CoachStyle) async throws -> Void

    @State private var style: CoachStyle
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(style: CoachStyle, onSave: @escaping (CoachStyle) async throws -> Void) {
        _style = State(initialValue: style)
        self.onSave = onSave
    }

    var body: some View {
        SheetScaffold(title: "Coaching style", detail: "Leave any of it and your coach decides.") {
            VStack(alignment: .leading, spacing: 22) {
                if let errorMessage { ErrorNote(message: errorMessage) }

                ChipGroup(label: "How it talks to you") {
                    ForEach(CoachStyle.Voice.allCases, id: \.self) { voice in
                        Chip(title: voice.title, isOn: style.voice == voice) { style.voice = style.voice == voice ? nil : voice }
                    }
                }
                ChipGroup(label: "Answers") {
                    ForEach(CoachStyle.Detail.allCases, id: \.self) { detail in
                        Chip(title: detail.title, isOn: style.detail == detail) { style.detail = style.detail == detail ? nil : detail }
                    }
                }
                ChipGroup(label: "How hard to progress") {
                    ForEach(CoachStyle.Push.allCases, id: \.self) { push in
                        Chip(title: push.title, isOn: style.push == push) { style.push = style.push == push ? nil : push }
                    }
                }
                ChipGroup(label: "Your split") {
                    ForEach(CoachStyle.splits, id: \.self) { split in
                        Chip(title: split, isOn: style.split == split) { style.split = style.split == split ? nil : split }
                    }
                }
                ChipGroup(label: "Where you train") {
                    ForEach(CoachStyle.equipment, id: \.self) { kit in
                        Chip(title: kit, isOn: style.equipment == kit) { style.equipment = style.equipment == kit ? nil : kit }
                    }
                }
                FormField(label: "Anything else", hint: "How you like to be spoken to, or what to leave out.") {
                    TextField("Anything else", text: $style.note, prompt: .placeholder("No talk about cardio, I hate it."), axis: .vertical)
                        .lineLimit(2...4)
                        .padding(.vertical, 12)
                        .accessibilityIdentifier("coachStyleNote")
                }
                .onChange(of: style.note) { _, text in style.note = String(text.prefix(CoachStyle.noteLimit)) }
            }
            .haptic(.selection, trigger: style)
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(isSaving)
            .accessibilityIdentifier("saveCoachStyle")
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        var trimmed = style
        trimmed.note = trimmed.note.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            do {
                try await onSave(trimmed)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}
