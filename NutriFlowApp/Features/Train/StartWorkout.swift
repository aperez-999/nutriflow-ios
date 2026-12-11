import SwiftUI

/// The top of Train: start a workout now, or log one already done. A session left open comes
/// back here first, so it can be finished.
struct StartWorkout: View {
    let unfinished: SessionDraft?
    let onStart: (SessionDraft) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let unfinished {
                VStack(alignment: .leading, spacing: 2) {
                    Text(unfinished.name.isEmpty ? "Workout in progress" : unfinished.name)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Text("Started \(unfinished.start.formatted(date: .omitted, time: .shortened)), \(unfinished.setCount) sets done")
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                Button("Pick it back up") { onStart(unfinished) }
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("resumeWorkout")
            } else {
                Button {
                    onStart(.live())
                } label: {
                    Label("Start a workout", systemImage: "play.fill")
                }
                .buttonStyle(InkButtonStyle())
                .accessibilityIdentifier("startWorkout")
                Button("Log one I already did") { onStart(.after()) }
                    .buttonStyle(OutlineButtonStyle())
                    .accessibilityIdentifier("logPastWorkout")
            }
        }
    }
}
