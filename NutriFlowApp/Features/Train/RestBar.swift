import SwiftUI

/// The rest between sets, counting down: why it's this long, 15 seconds less or more, and skip.
/// Shows nothing when there's no rest.
struct RestBar: View {
    private var clock: RestClock { .shared }

    var body: some View {
        Group {
            if let rest = clock.current {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    bar(rest, left: max(0, Int(rest.ends.timeIntervalSince(context.date).rounded(.up))))
                }
                .transition(.nfArrive)
                .onAppear { clock.shown += 1 }
                .onDisappear { clock.shown -= 1 }
                .task(id: rest.ends) {
                    // Over and left alone, it goes by itself.
                    try? await Task.sleep(for: .seconds(max(0, rest.ends.timeIntervalSinceNow) + RestClock.staleAfter))
                    if !Task.isCancelled { clock.stop() }
                }
            }
        }
        .animation(.nfBase, value: clock.current == nil)
    }

    private func bar(_ rest: RestClock.Rest, left: Int) -> some View {
        AdaptiveRow(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(left > 0 ? "Rest \(Self.clockText(left))" : "Rest’s over")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                    .contentTransition(.numericText(countsDown: true))
                Text(clock.isSilent ? "Notifications are off, so keep the app open" : left > 0 ? rest.reason : rest.next ?? "Time for your next set")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("restTimer")
            HStack(spacing: 4) {
                if left > 0 {
                    step("minus", "15 seconds less", by: -RestClock.step)
                    step("plus", "15 seconds more", by: RestClock.step)
                }
                Button(left > 0 ? "Skip" : "OK") { clock.stop() }
                    .nfFont(.label)
                    .foregroundStyle(Flow.train.text)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel(left > 0 ? "Skip the rest" : "OK")
                    .accessibilityIdentifier("skipRest")
            }
        }
        // Pinned over the page, so it can't take all of it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Flow.train.subtle, in: .rect(cornerRadius: Radius.control))
        .sensoryFeedback(.warning, trigger: left == 0) { _, over in over }
        .sensoryFeedback(.selection, trigger: rest.length)
    }

    private func step(_ systemImage: String, _ label: String, by seconds: Int) -> some View {
        Button { clock.change(by: seconds) } label: {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Flow.train.text)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .accessibilityIdentifier("rest-\(systemImage)")
    }

    static func clockText(_ seconds: Int) -> String { "\(seconds / 60):\(String(format: "%02d", seconds % 60))" }
}
