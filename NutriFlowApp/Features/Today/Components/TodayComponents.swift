import SwiftUI

/// One line of the day: the flow's icon and name with a fact under it, and on the right its
/// number with a chevron, or a control like water's − and +. Tapping the line goes where that
/// flow is kept.
/// Anything under it (a bar, the week's days) sits in line with the name.
struct FlowRow<Trailing: View, Below: View>: View {
    let flow: Flow
    /// The fact under the name: "28 of 150 g protein".
    let detail: String
    /// "380 / 2,000 kcal", part of the tap; nil when a control takes its place.
    var value: String?
    let action: () -> Void
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var below: Below

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Button(action: action) {
                    HStack(spacing: 12) {
                        FlowIcon(flow: flow)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(flow.name)
                                .nfFont(.headline)
                                .foregroundStyle(.ink)
                            Text(detail)
                                .nfFont(.caption)
                                .foregroundStyle(.inkMuted)
                                .lineLimit(value == nil ? 2 : 1)
                                .minimumScaleFactor(0.85)
                                .contentTransition(.opacity)
                        }
                        Spacer(minLength: 8)
                        if let value {
                            Text(value)
                                .nfFont(.label)
                                .foregroundStyle(.ink)
                                .monospacedDigit()
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .contentTransition(.numericText())
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.inkMuted)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("plan-\(flow.name)")
                trailing
            }
            below
                .padding(.leading, 40)
        }
        .padding(.vertical, 14)
    }
}

/// This week as a letter a day, filled on days with a workout and ringed today.
struct WeekDots: View {
    let days: [DayKey]
    let initials: [String]
    let trained: Set<DayKey>
    let today: DayKey

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(days.enumerated()), id: \.offset) { index, day in
                let done = trained.contains(day)
                Text(initials[index])
                    .nfFont(.caption)
                    .foregroundStyle(done ? Color.white : day > today ? Color.inkMuted.opacity(0.6) : Color.inkMuted)
                    .frame(width: 24, height: 24)
                    .background(done ? Flow.train.solid : Color.clear, in: .circle)
                    .overlay(Circle().strokeBorder(day == today && !done ? Flow.train.solid : Color.clear, lineWidth: 1.5))
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Trained on \(days.filter(trained.contains).count) of \(days.count) days this week")
        .accessibilityIdentifier("weekDots")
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
            Circle()
                .fill(flow.solid)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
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
                .foregroundStyle(tier >= .week ? Flow.train.solid : Color.inkMuted)
            Text("\(streak)-day streak")
                .nfFont(.caption)
                .foregroundStyle(.ink)
                .contentTransition(.numericText(value: Double(streak)))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("streak")
    }
}

/// Today's hello: "Good morning, Alex". Morning until noon, afternoon until five, then evening.
enum Greeting {
    static func text(hour: Int, name: String) -> String {
        let part = switch hour {
        case 5..<12: "morning"
        case 12..<17: "afternoon"
        default: "evening"
        }
        let first = name.split(separator: " ").first.map(String.init) ?? ""
        guard !first.isEmpty, first.count <= 20, !first.contains("@") else { return "Good \(part)" }
        return "Good \(part), \(first.prefix(1).uppercased() + first.dropFirst())"
    }
}
