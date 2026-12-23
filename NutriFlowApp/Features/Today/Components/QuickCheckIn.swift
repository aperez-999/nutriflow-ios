import SwiftUI

/// The morning check-in in two taps: how you feel, then the time there is to train, which
/// makes today's plan. Each tap saves. Sleep and soreness are behind a link.
struct QuickCheckIn: View {
    /// How you feel is in; now the time.
    let asksTime: Bool
    let onPick: (EnergyChoice) async -> Void
    /// The time picked, or nil to skip it.
    let onTime: (TrainingTime?) async -> Void
    let onMore: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var saving: String?

    var body: some View {
        ZStack(alignment: .topLeading) {
            if asksTime {
                step(title: "Time to train today?", choices: TrainingTime.allCases,
                     id: { "quickTime-\($0.rawValue)" }, label: \.title) { await onTime($0) } footer: {
                    HStack {
                        link("Skip", id: "skipTime", muted: true) { Task { await onTime(nil) } }
                        Spacer()
                        link("Sleep and soreness", id: "fullCheckIn", action: onMore)
                    }
                }
                .transition(stepTransition(from: .trailing))
            } else {
                step(title: "How do you feel?", choices: EnergyChoice.allCases,
                     id: { "quickCheckIn-\($0.rawValue)" }, label: label) { await onPick($0) } footer: {
                    link("Add sleep, soreness or time", id: "fullCheckIn", action: onMore)
                }
                .transition(stepTransition(from: .leading))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The questions slide within the panel, not over its edge.
        .clipped()
        .panel()
        .animation(.nfExpand, value: asksTime)
    }

    /// A question, a row of answers (each saves), and the links under them.
    private func step<Choice: Identifiable>(title: String, choices: [Choice], id: @escaping (Choice) -> String,
                                            label: @escaping (Choice) -> String,
                                            pick: @escaping (Choice) async -> Void,
                                            @ViewBuilder footer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .nfFont(.headline)
                .foregroundStyle(.ink)
            HStack(spacing: 10) {
                ForEach(choices) { choice in
                    let key = id(choice)
                    Button {
                        Task {
                            saving = key
                            await pick(choice)
                            saving = nil
                        }
                    } label: {
                        ZStack {
                            Text(label(choice)).opacity(saving == key ? 0 : 1)
                            if saving == key { ProgressView() }
                        }
                        .nfFont(.label)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Flow.recover.subtle, in: .rect(cornerRadius: Radius.control, style: .continuous))
                    }
                    .buttonStyle(PressableStyle())
                    .disabled(saving != nil)
                    .accessibilityIdentifier(key)
                }
            }
            footer()
        }
    }

    private func link(_ title: String, id: String, muted: Bool = false, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .nfFont(.caption)
            .foregroundStyle(muted ? AnyShapeStyle(.inkMuted) : AnyShapeStyle(.tint))
            .frame(minHeight: 32)
            .disabled(saving != nil)
            .accessibilityIdentifier(id)
    }

    /// The time comes in from the right as how you feel leaves to the left; with Reduce Motion,
    /// they fade.
    private func stepTransition(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    private func label(_ choice: EnergyChoice) -> String {
        switch choice {
        case .low: "Tired"
        case .ok: "Fine"
        case .high: "Great"
        }
    }
}
