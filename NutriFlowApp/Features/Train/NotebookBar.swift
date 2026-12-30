import SwiftUI

/// The top of Train: one line to write or say what was done, and a way to track a session
/// live. A live session left open comes back here first, so it can be finished.
struct NotebookBar: View {
    let unfinished: SessionDraft?
    let onWrite: () -> Void
    let onSay: () -> Void
    let onLive: (SessionDraft) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let unfinished {
                Button { onLive(unfinished) } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(unfinished.name.isEmpty ? "Workout in progress" : unfinished.name)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                            Text("Started \(unfinished.start.formatted(date: .omitted, time: .shortened)), \(unfinished.setCount) \(unfinished.setCount == 1 ? "set" : "sets") done")
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                        }
                        Spacer(minLength: 8)
                        Text("Pick it back up")
                            .nfFont(.label)
                            .foregroundStyle(Flow.train.text)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 64)
                    .background(Flow.train.subtle, in: .rect(cornerRadius: Radius.control))
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("resumeWorkout")
            }

            HStack(spacing: 8) {
                Button(action: onWrite) {
                    HStack(spacing: 10) {
                        Image(systemName: "square.and.pencil")
                            .foregroundStyle(.inkMuted)
                        Text("What did you train?")
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Write a workout")
                .accessibilityIdentifier("writeWorkout")

                Button("Say it", systemImage: "mic", action: onSay)
                    .labelStyle(.iconOnly)
                    .font(.body.weight(.medium))
                    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    .foregroundStyle(Flow.train.text)
                    .frame(width: 52, height: 52)
                    .accessibilityLabel("Say a workout")
                    .accessibilityIdentifier("sayWorkoutBar")
            }
            .background(.themeSurface, in: .rect(cornerRadius: Radius.control))

            if unfinished == nil {
                Button { onLive(.live()) } label: {
                    Label("Track one live, set by set", systemImage: "timer")
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("startWorkout")
            }
        }
    }
}
