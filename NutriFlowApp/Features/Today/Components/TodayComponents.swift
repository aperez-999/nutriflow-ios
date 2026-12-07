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
            CountingNumber(value: score, font: .number(size * 0.38))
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

/// One flow on Today: where it stands in one line, with a thin bar toward the goal. A tap
/// opens today's advice for it, and anything to change, such as the weekly goal.
struct FlowRow<Extra: View>: View {
    let flow: Flow
    /// Where it stands, as "1,240 / 2,000 kcal".
    let value: String
    /// Toward the goal, 0 to 1; no bar without one.
    var fraction: Double?
    let advice: DaySummary.Plan.Advice
    /// One more line when open, in the flow's color.
    let status: String
    @ViewBuilder var extra: Extra

    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.nfExpand) { isOpen.toggle() }
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        FlowIcon(flow: flow)
                        Text(flow.name)
                            .nfFont(.headline)
                            .foregroundStyle(.ink)
                        Spacer(minLength: 8)
                        Text(value)
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .contentTransition(.numericText())
                        Image(systemName: "chevron.down")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.inkMuted)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                    }
                    if let fraction {
                        FillBar(fraction: fraction, color: flow.solid, track: Color.ink.opacity(0.06), height: 4)
                            .padding(.leading, 40)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(isOpen ? "Shows less" : "Shows today’s advice")
            .accessibilityIdentifier("plan-\(flow.name)")

            if isOpen {
                VStack(alignment: .leading, spacing: 8) {
                    Text(advice.headline)
                        .nfFont(.headline)
                        .foregroundStyle(.ink)
                    Text(advice.detail)
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(status)
                        .nfFont(.caption)
                        .foregroundStyle(flow.text)
                    extra
                }
                .padding(.leading, 40)
                .transition(.nfArrive)
            }
        }
        .padding(.vertical, 16)
    }
}

extension FlowRow where Extra == EmptyView {
    init(flow: Flow, value: String, fraction: Double? = nil, advice: DaySummary.Plan.Advice, status: String) {
        self.init(flow: flow, value: value, fraction: fraction, advice: advice, status: status) { EmptyView() }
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
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                Text(detail)
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
            Spacer(minLength: 8)
            Text(figure)
                .nfFont(.label)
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

/// A flow's symbol in a tinted circle.
struct FlowIcon: View {
    let flow: Flow
    var systemImage: String?
    var size: CGFloat = 28

    var body: some View {
        Image(systemName: systemImage ?? flow.icon)
            .font(.system(size: size * 0.46, weight: .semibold))
            .foregroundStyle(flow.text)
            .frame(width: size, height: size)
            .background(flow.subtle, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Days in a row, with a flame that grows with the streak: an outline to start, filled from
/// three days, on a tint from a week, solid from two weeks.
struct StreakBadge: View {
    let streak: Int

    enum Tier: Int, Comparable {
        case spark, flame, week, blaze
        init(_ streak: Int) {
            self = switch streak {
            case ..<3: .spark
            case 3..<7: .flame
            case 7..<14: .week
            default: .blaze
            }
        }
        static func < (a: Tier, b: Tier) -> Bool { a.rawValue < b.rawValue }
    }

    var body: some View {
        let tier = Tier(streak)
        HStack(spacing: 4) {
            Image(systemName: tier == .spark ? "flame" : "flame.fill")
                .font(.system(size: tier >= .week ? 15 : 13, weight: .semibold))
                .foregroundStyle(tier == .blaze ? Color.onInk : Flow.train.solid)
                .symbolEffect(.bounce, value: streak)
            Text("\(streak)-day streak")
                .nfFont(.caption)
                .foregroundStyle(tier == .blaze ? Color.onInk : Color.ink)
                .contentTransition(.numericText(value: Double(streak)))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(tier == .blaze ? Flow.train.solid : tier == .week ? Flow.train.subtle : Color.clear, in: .capsule)
        .overlay(Capsule().strokeBorder(tier >= .week ? Color.clear : Color.border))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("streak")
    }
}
