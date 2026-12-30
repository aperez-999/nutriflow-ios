import SwiftUI

/// Train's first panel: today's session for today, where it came from, and Start. Once trained
/// today, what was done and what's next.
struct TrainingTodayCard: View {
    let today: TrainingToday
    let onStart: () -> Void
    let onOpenPlan: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            AdaptiveRow {
                Text(Date.now.formatted(.dateTime.weekday(.wide)))
                    .nfFont(.caption)
                    .foregroundStyle(Flow.train.text)
                Spacer()
                Text(today.note)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("trainingNote")
            }

            switch today.state {
            case .session(let title, let minutes, let exercises):
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .accessibilityIdentifier("trainingToday")
                    Text(exercises.isEmpty ? "\(minutes) min" : "\(minutes) min, \(exercises.prefix(3).joined(separator: ", "))\(exercises.count > 3 ? " and \(exercises.count - 3) more" : "")")
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(2)
                }
                HStack(spacing: 10) {
                    Button(action: onStart) {
                        Label("Start", systemImage: "play.fill")
                    }
                    .buttonStyle(InkButtonStyle())
                    .accessibilityIdentifier("startToday")
                    if let id = today.planID {
                        Button("Plan") { onOpenPlan(id) }
                            .buttonStyle(OutlineButtonStyle())
                            .frame(maxWidth: 110)
                    }
                }
            case .done(let name):
                Label(name, systemImage: "checkmark.circle.fill")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("trainingToday")
                if let next = today.next {
                    Text(next).nfFont(.label).foregroundStyle(.inkMuted)
                }
            case .rest:
                Text("Rest day")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .accessibilityIdentifier("trainingToday")
                if let next = today.next {
                    Text(next).nfFont(.label).foregroundStyle(.inkMuted)
                }
            }
        }
        .padding(Space.inset)
        .background(.themeSurface, in: .rect(cornerRadius: Radius.panel))
        .animation(.nfBase, value: today)
    }
}
