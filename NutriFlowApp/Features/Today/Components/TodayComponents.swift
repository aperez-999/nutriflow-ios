import SwiftUI

extension Readiness.Level {
    /// Each verdict wears the color of the flow it is about.
    var flow: Flow {
        switch self {
        case .high: .train
        case .moderate: .fuel
        case .low: .recover
        }
    }
}

/// The readiness score as a ring that draws to the score, with the number counting up inside.
struct ScoreRing: View {
    let score: Int
    var size: CGFloat = 104

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.ink.opacity(0.08), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: shown)
                .stroke(Color.recover, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            CountingNumber(value: score, font: .custom("BigShoulders-ExtraBold", size: size * 0.38, relativeTo: .title))
                .foregroundStyle(.ink)
        }
        .frame(width: size, height: size)
        .onAppear { draw() }
        .onChange(of: score) { draw() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Readiness \(score) of 100")
    }

    private func draw() {
        let target = Double(clamp(score, 0, 100)) / 100
        if reduceMotion {
            shown = target
        } else {
            withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 1)) { shown = target }
        }
    }
}

/// A tile tinted in its flow's color: the label, one big number toward a goal, and a bar.
struct FlowTile: View {
    let flow: Flow
    let label: String
    let value: Int
    let unit: String
    let fraction: Double
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label)
                .font(.nfLabel)
                .foregroundStyle(flow.text)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                CountingNumber(value: value)
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(unit)
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            FillBar(fraction: fraction, color: flow.solid, track: .surface)
            if let detail {
                Text(detail)
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(flow.subtle, in: .rect(cornerRadius: Radius.panel))
        .accessibilityElement(children: .combine)
    }
}

/// One flow in "Today's plan": its status, and the advice for today.
/// One flow's plan for today: a one-line headline; tap for the fuller advice and where it stands.
struct PlanRow: View {
    let flow: Flow
    let advice: DaySummary.Plan.Advice
    let status: String

    @State private var isOpen = false

    var body: some View {
        Button {
            withAnimation(.nfBase) { isOpen.toggle() }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(flow.solid)
                    .frame(width: 10, height: 10)
                    .padding(.top, 6)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(flow.name)
                            .font(.nfHeadline)
                            .foregroundStyle(.ink)
                        Text(advice.headline)
                            .font(.nfBody)
                            .foregroundStyle(.ink)
                            .lineLimit(isOpen ? nil : 1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.inkMuted)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                    if isOpen {
                        Text(advice.detail)
                            .font(.nfBody)
                            .foregroundStyle(.inkMuted)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(status)
                            .font(.nfCaption)
                            .foregroundStyle(flow.text)
                    }
                }
            }
            .padding(.vertical, 14)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(isOpen ? "Shows less" : "Shows the full advice")
        .accessibilityIdentifier("plan-\(flow.name)")
    }
}

/// A logged meal or workout in today's list.
struct LogRow: View {
    struct Action {
        let title: String
        let systemImage: String
        let run: () -> Void
    }

    let flow: Flow
    let title: String
    let detail: String
    let figure: String
    /// Another thing to do with the entry, such as logging it again today.
    var extra: Action?
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(flow.solid)
                .frame(width: 4, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text(detail)
                    .font(.nfCaption)
                    .foregroundStyle(.inkMuted)
            }
            Spacer(minLength: 8)
            Text(figure)
                .font(.nfLabel)
                .foregroundStyle(.ink)
            Menu {
                actions
            } label: {
                Image(systemName: "ellipsis")
                    .foregroundStyle(.inkMuted)
                    .frame(width: 32, height: 44)
                    .contentShape(.rect)
            }
            .accessibilityLabel("More for \(title)")
        }
        .padding(.vertical, 6)
        .contentShape(.rect)
        .contextMenu { actions }
    }

    @ViewBuilder
    private var actions: some View {
        if let extra {
            Button(extra.title, systemImage: extra.systemImage, action: extra.run)
        }
        Button("Delete", systemImage: "trash", role: .destructive, action: onDelete)
    }
}
