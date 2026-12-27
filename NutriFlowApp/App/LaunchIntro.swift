import SwiftUI

/// The short brand moment the first time the app is opened: the logo's three bars fill in turn,
/// the name rises in, and "Fuel. Train. Recover." lands word by word in each flow's color. Then
/// it fades into the app, which has been loading underneath. A tap skips it; with Reduce Motion
/// it is a brief, still logo.
struct LaunchIntro: View {
    /// Stays on the finished logo until tapped (UI tests use it to see the intro).
    var holds = false
    let onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var barsFilled = [false, false, false]
    @State private var nameShown = false
    @State private var wordsShown = 0
    @State private var finished = false

    private let bars: [(flow: Flow, width: CGFloat)] = [(.fuel, 1), (.train, 0.7), (.recover, 0.85)]
    private let words: [(text: String, flow: Flow)] = [("Fuel.", .fuel), ("Train.", .train), ("Recover.", .recover)]

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()

            VStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach(bars.indices, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(bars[index].flow.solid)
                            .frame(width: 120 * bars[index].width, height: 26)
                            .scaleEffect(x: barsFilled[index] ? 1 : 0.001, anchor: .leading)
                    }
                }
                .frame(width: 120, alignment: .leading)

                VStack(spacing: 10) {
                    Text("NutriFlow")
                        .nfFont(.display)
                        .foregroundStyle(.ink)
                        .opacity(nameShown ? 1 : 0)
                        .offset(y: nameShown ? 0 : 10)
                    HStack(spacing: 8) {
                        ForEach(words.indices, id: \.self) { index in
                            Text(words[index].text)
                                .nfFont(.headline)
                                .foregroundStyle(words[index].flow.text)
                                .opacity(index < wordsShown ? 1 : 0)
                                .offset(y: index < wordsShown ? 0 : 6)
                        }
                    }
                }
            }
            .scaleEffect(finished ? 1.04 : 1)
        }
        .ignoresSafeArea(.keyboard)
        .contentShape(.rect)
        .onTapGesture { finish() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("NutriFlow")
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("launchIntro")
        .sensoryFeedback(.impact(weight: .light, intensity: 0.6), trigger: barsFilled[2]) { _, filled in filled }
        .task { await play() }
    }

    private func play() async {
        if reduceMotion {
            barsFilled = [true, true, true]
            nameShown = true
            wordsShown = words.count
            try? await Task.sleep(for: .milliseconds(600))
            if !holds { finish() }
            return
        }
        for index in bars.indices {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.82)) { barsFilled[index] = true }
            try? await Task.sleep(for: .milliseconds(120))
        }
        try? await Task.sleep(for: .milliseconds(180))
        withAnimation(.nfBase) { nameShown = true }
        try? await Task.sleep(for: .milliseconds(220))
        for index in words.indices {
            withAnimation(.nfBase) { wordsShown = index + 1 }
            try? await Task.sleep(for: .milliseconds(140))
        }
        try? await Task.sleep(for: .milliseconds(380))
        if !holds { finish() }
    }

    private func finish() {
        guard !finished else { return }
        withAnimation(.nfBase) { finished = true }
        onFinish()
    }
}

extension EnvironmentValues {
    /// True while the launch intro covers the app, so screens underneath wait before
    /// focusing a field (a keyboard would slide up over the intro).
    @Entry var introPlaying = false
}

#Preview {
    LaunchIntro {}
}
