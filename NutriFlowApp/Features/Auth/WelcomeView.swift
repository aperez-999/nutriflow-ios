import SwiftUI

struct WelcomeView: View {
    let onSignUp: () -> Void
    let onLogIn: () -> Void

    /// The verdict card's height when the page scrolls; grows with the text size.
    @ScaledMetric(relativeTo: .body) private var cardHeight = 300.0

    var body: some View {
        // Everything on one screen when it fits; with large text, the same page scrolls.
        ViewThatFits(in: .vertical) {
            page(cardHeight: nil)
            ScrollView { page(cardHeight: cardHeight) }
        }
        .background(.canvas)
        .toolbar(.hidden, for: .navigationBar)
    }

    private func page(cardHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 24) {
            Wordmark()
                .padding(.top, 8)

            VerdictShowcase(height: cardHeight)

            VStack(alignment: .leading, spacing: 8) {
                Text("Not another calorie counter.")
                    .font(.nfHeadline)
                    .foregroundStyle(.ink)
                Text("What you eat, how you train and how you feel, turned into one call for the day.")
                    .font(.nfBody)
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
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
    }
}

/// The three daily verdicts NutriFlow gives, as swipeable cards tinted in their flow.
/// They advance on their own until the user swipes or picks one; with Reduce Motion they don't.
struct VerdictShowcase: View {
    struct Verdict: Identifiable {
        let flow: Flow
        let title: String
        let readiness: Int
        /// How full each flow is, 0 to 1: fuel, train, recover.
        let flows: [Double]
        let note: String
        var id: String { title }
    }

    static let verdicts = [
        Verdict(flow: .train, title: "Push day.", readiness: 84, flows: [0.86, 0.7, 0.9],
                note: "Slept well and fueled well. Go after the main lift."),
        Verdict(flow: .fuel, title: "Steady day.", readiness: 66, flows: [0.62, 0.8, 0.58],
                note: "Good, not great. Quality reps, and leave a little in reserve."),
        Verdict(flow: .recover, title: "Recovery day.", readiness: 41, flows: [0.5, 0.92, 0.3],
                note: "Short sleep, sore legs. Walk, stretch and eat well. Tomorrow counts more."),
    ]

    /// A fixed height when the page scrolls; otherwise the card takes the room there is.
    var height: CGFloat?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selection = verdicts[0].id
    @State private var isCycling = true

    var body: some View {
        VStack(spacing: 14) {
            TabView(selection: $selection) {
                ForEach(Self.verdicts) { verdict in
                    VerdictCard(verdict: verdict, isShown: selection == verdict.id)
                        .tag(verdict.id)
                        .padding(.horizontal, 1)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .frame(minHeight: height ?? 280)
            .frame(height: height)
            .simultaneousGesture(DragGesture(minimumDistance: 10).onChanged { _ in isCycling = false })

            HStack(spacing: 6) {
                ForEach(Self.verdicts) { verdict in
                    let isSelected = selection == verdict.id
                    Button {
                        isCycling = false
                        withAnimation(.nfBase) { selection = verdict.id }
                    } label: {
                        Capsule()
                            .fill(isSelected ? verdict.flow.solid : Color.border)
                            .frame(width: isSelected ? 22 : 8, height: 8)
                            .frame(minWidth: 30, minHeight: 30)
                    }
                    .accessibilityLabel(verdict.title)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .animation(.nfPress, value: selection)
        }
        .sensoryFeedback(.selection, trigger: selection) { _, _ in !isCycling }
        .task(id: isCycling) {
            guard isCycling, !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                let next = (Self.verdicts.firstIndex { $0.id == selection } ?? 0) + 1
                withAnimation(.easeInOut(duration: 0.45)) {
                    selection = Self.verdicts[next % Self.verdicts.count].id
                }
            }
        }
    }
}

private struct VerdictCard: View {
    let verdict: VerdictShowcase.Verdict
    /// The bar and the score animate in each time the card comes into view.
    let isShown: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("This morning")
                    .font(.nfLabel)
                    .foregroundStyle(verdict.flow.text)
                Spacer()
                Text("Readiness")
                    .font(.nfLabel)
                    .foregroundStyle(verdict.flow.text)
                CountingNumber(value: isShown ? verdict.readiness : 0, font: .nfFigure)
                    .foregroundStyle(.ink)
            }

            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                ForEach(Array(zip([Flow.fuel, .train, .recover], verdict.flows)), id: \.0) { flow, fraction in
                    GridRow {
                        Text(flow.name)
                            .font(.nfCaption)
                            .foregroundStyle(.ink)
                        FillBar(fraction: isShown ? fraction : 0, color: flow.solid, track: Color.ink.opacity(0.08))
                    }
                }
            }
            .padding(.top, 20)

            Spacer(minLength: 20)

            Text(verdict.title)
                .font(.nfHero)
                .foregroundStyle(verdict.flow.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text(verdict.note)
                .font(.nfBody)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(verdict.flow.subtle, in: .rect(cornerRadius: Radius.panel))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(verdict.flow.solid.opacity(0.25)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(verdict.title) Readiness \(verdict.readiness). \(verdict.note)")
    }
}

#Preview {
    WelcomeView(onSignUp: {}, onLogIn: {})
}
