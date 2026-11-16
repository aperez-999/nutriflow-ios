import SwiftUI

/// "Why 44": each part of the readiness score, with its points and one plain line, so the
/// verdict is never a black box.
struct ReadinessSheet: View {
    @Environment(\.dismiss) private var dismiss
    let readiness: Readiness
    let checkIn: CheckIn?
    let onCheckIn: () -> Void

    var body: some View {
        let breakdown = ReadinessBreakdown(readiness: readiness, checkIn: checkIn)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 16) {
                        ScoreRing(score: readiness.score, size: 72)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Why \(readiness.score)")
                                .nfFont(.title)
                                .foregroundStyle(.ink)
                                .accessibilityAddTraits(.isHeader)
                            Text("\(readiness.level.verdict).")
                                .nfFont(.headline)
                                .foregroundStyle(readiness.level.flow.text)
                        }
                    }

                    VStack(alignment: .leading, spacing: 0) {
                        Text("From your logs: \(breakdown.logPoints) of 100")
                            .nfFont(.label)
                            .foregroundStyle(.inkMuted)
                            .padding(.bottom, 6)
                        ForEach(breakdown.fromLogs) { part in
                            PartRow(part: part, flow: .train)
                            if part != breakdown.fromLogs.last { RowDivider() }
                        }
                    }
                    .panel()

                    if let feeling = breakdown.fromCheckIn {
                        PartRow(part: feeling, flow: .recover)
                            .panel()
                    }

                    Text(breakdown.blend)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Space.page)
            }
            .background(.canvas)
            .safeAreaInset(edge: .bottom) {
                Button(checkIn == nil ? "Check in" : "Edit check-in") { onCheckIn() }
                    .buttonStyle(InkButtonStyle())
                    .padding(.horizontal, Space.page)
                    .padding(.vertical, 12)
                    .background(.canvas)
                    .accessibilityIdentifier("breakdownCheckIn")
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.ink)
                }
            }
        }
        .presentationDetents([.large])
    }
}

private struct PartRow: View {
    let part: ReadinessBreakdown.Part
    let flow: Flow

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(part.title)
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Spacer()
                Text("\(part.points) / \(part.maximum)")
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .monospacedDigit()
            }
            FillBar(fraction: part.fraction, color: flow.solid, track: .surfaceMuted, height: 6)
            Text(part.explanation)
                .nfFont(.body)
                .foregroundStyle(.inkMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}
