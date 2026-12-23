import SwiftUI

struct WelcomeView: View {
    let onSignUp: () -> Void
    let onLogIn: () -> Void

    /// The sample page's height when the page scrolls; grows with the text size.
    @ScaledMetric(relativeTo: .body) private var cardHeight = 300.0

    var body: some View {
        // Everything on one screen when it fits; with large text, the same page scrolls.
        ViewThatFits(in: .vertical) {
            page(cardHeight: nil)
            ScrollView { page(cardHeight: cardHeight) }
        }
        .themedBackground()
        .toolbar(.hidden, for: .navigationBar)
    }

    private func page(cardHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Wordmark()
                .padding(.top, 8)

            SamplePage(height: cardHeight)

            VStack(alignment: .leading, spacing: 8) {
                Text("Log it in a sentence.")
                    .nfFont(.headline)
                    .foregroundStyle(.ink)
                Text("Say or type what you ate and how you trained. NutriFlow keeps the numbers.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 12) {
                Button("Create account", action: onSignUp)
                    .buttonStyle(InkButtonStyle())
                Button("Log in", action: onLogIn)
                    .buttonStyle(OutlineButtonStyle())
            }
        }
        .padding(.horizontal, Space.page)
        .padding(.bottom, 12)
    }
}

/// A sample day written the way you'd say it, each line read into what NutriFlow keeps.
/// The lines come in one after another; with Reduce Motion they are all there at once.
struct SamplePage: View {
    struct Line: Identifiable {
        let said: String
        let kept: String
        let flow: Flow
        var id: String { said }
    }

    static let lines = [
        Line(said: "oats, a banana and coffee", kept: "410 kcal", flow: .fuel),
        Line(said: "chicken rice bowl", kept: "640 kcal", flow: .fuel),
        Line(said: "bench 135 x 8, 8, 6", kept: "Bench Press", flow: .train),
        Line(said: "dips bw x 12, 10", kept: "Dips", flow: .train),
        Line(said: "slept about 7 hours", kept: "7 h", flow: .recover),
    ]

    var height: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Tuesday")
                .nfFont(.label)
                .foregroundStyle(.inkMuted)
                .padding(.bottom, 12)
            ForEach(Array(Self.lines.enumerated()), id: \.element.id) { index, line in
                if index > 0 { RowDivider() }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(line.said)
                        .nfFont(.body)
                        .foregroundStyle(.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 8)
                    Text(line.kept)
                        .nfFont(.label)
                        .foregroundStyle(line.flow.text)
                        .lineLimit(1)
                }
                .padding(.vertical, 12)
                .opacity(index < shown ? 1 : 0)
                .offset(y: index < shown ? 0 : 6)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: height, alignment: .topLeading)
        .panel(padding: 20)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("A sample day: " + Self.lines.map { "\($0.said), \($0.kept)" }.joined(separator: ". "))
        .task {
            guard !reduceMotion else { shown = Self.lines.count; return }
            for count in 1...Self.lines.count {
                try? await Task.sleep(for: .milliseconds(count == 1 ? 300 : 550))
                guard !Task.isCancelled else { return }
                withAnimation(.nfBase) { shown = count }
            }
        }
    }
}

#Preview {
    WelcomeView(onSignUp: {}, onLogIn: {})
}
