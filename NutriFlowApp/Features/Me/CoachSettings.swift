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
        SheetScaffold(title: "About you", detail: "Your coach reads this before every answer and plan.") {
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
            .sensoryFeedback(.selection, trigger: about.diet)
            .sensoryFeedback(.selection, trigger: about.goal)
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
                Text("Things you told your coach in chats. It reads them before every answer, here and on the website. Swipe one away to make it forget.")
                    .font(.nfBody)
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
                    Text("Nothing yet. Mention a diet, an injury or your schedule in a chat and it keeps it.")
                        .font(.nfBody)
                        .foregroundStyle(.inkMuted)
                        .listRowBackground(Color.surface)
                case let notes?:
                    ForEach(notes) { note in
                        Text(note.text)
                            .font(.nfBody)
                            .foregroundStyle(.ink)
                            .listRowBackground(Color.surface)
                            .swipeActions {
                                Button("Forget", systemImage: "trash", role: .destructive) { forget(note) }
                            }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(.canvas)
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
                .font(.nfLabel)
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
                .font(.nfLabel)
                .foregroundStyle(isOn ? Color.onInk : Color.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(isOn ? Color.ink : Color.surface, in: .capsule)
                .overlay(Capsule().strokeBorder(isOn ? Color.ink : Color.border))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(.nfFast, value: isOn)
    }
}
