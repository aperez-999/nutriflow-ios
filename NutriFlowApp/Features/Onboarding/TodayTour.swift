import SwiftUI

/// The first look at Today: three stops, each a spotlight on the real thing with one line about
/// it. Shown once per account, after the welcome.
enum TourStop: Int, CaseIterable {
    case checkIn, readiness, logMeal

    var title: String {
        switch self {
        case .checkIn: "Start here each morning"
        case .readiness: "Why the day is what it is"
        case .logMeal: "Log what you eat"
        }
    }

    var line: String {
        switch self {
        case .checkIn: "Twenty seconds on sleep and how you feel sets today’s verdict."
        case .readiness: "Tap your readiness any time to see what moved it."
        case .logMeal: "Search, scan, or describe it in words. Portions fit what’s left of your day."
        }
    }
}

private struct TourAnchors: PreferenceKey {
    static let defaultValue: [TourStop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TourStop: Anchor<CGRect>], nextValue: () -> [TourStop: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks the view a tour stop points at.
    func tourStop(_ stop: TourStop) -> some View {
        anchorPreference(key: TourAnchors.self, value: .bounds) { [stop: $0] }
    }

    /// Shows the tour over this view while `stop` is set; Next moves on, and the last one ends it.
    func tour(_ stop: Binding<TourStop?>) -> some View {
        overlayPreferenceValue(TourAnchors.self) { anchors in
            GeometryReader { proxy in
                if let current = stop.wrappedValue, let anchor = anchors[current] {
                    TourSpotlight(stop: current, frame: proxy[anchor]) {
                        withAnimation(.nfBase) { stop.wrappedValue = TourStop(rawValue: current.rawValue + 1) }
                    } onEnd: {
                        withAnimation(.nfBase) { stop.wrappedValue = nil }
                    }
                    .transition(.opacity)
                }
            }
        }
    }
}

private struct TourSpotlight: View {
    let stop: TourStop
    let frame: CGRect
    let onNext: () -> Void
    let onEnd: () -> Void

    private var isLast: Bool { stop == TourStop.allCases.last }

    var body: some View {
        GeometryReader { proxy in
            let hole = frame.insetBy(dx: -8, dy: -8)
            // The card goes below the spotlight, or above it when there isn't room.
            let below = hole.maxY + 190 < proxy.size.height
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.55)
                    .mask {
                        Rectangle()
                            .overlay {
                                RoundedRectangle(cornerRadius: 12)
                                    .frame(width: hole.width, height: hole.height)
                                    .position(x: hole.midX, y: hole.midY)
                                    .blendMode(.destinationOut)
                            }
                            .compositingGroup()
                    }
                    .contentShape(.rect)
                    .onTapGesture(perform: onNext)

                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(.white.opacity(0.9), lineWidth: 2)
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)

                card
                    .padding(.horizontal, 20)
                    .frame(width: proxy.size.width)
                    .offset(y: below ? hole.maxY + 14 : max(hole.minY - 186, 8))
            }
        }
        .animation(.nfBase, value: stop)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(stop.rawValue + 1) of \(TourStop.allCases.count)")
                .font(.nfCaption)
                .foregroundStyle(.inkMuted)
            Text(stop.title)
                .font(.nfHeadline)
                .foregroundStyle(.ink)
            Text(stop.line)
                .font(.nfBody)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if !isLast {
                    Button("Skip tour", action: onEnd)
                        .font(.nfLabel)
                        .foregroundStyle(.inkMuted)
                }
                Spacer()
                Button(isLast ? "Got it" : "Next", action: isLast ? onEnd : onNext)
                    .font(.nfLabel)
                    .foregroundStyle(.onInk)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(.ink, in: .capsule)
                    .accessibilityIdentifier("tourNext")
            }
        }
        .padding(16)
        .background(.surface, in: .rect(cornerRadius: Radius.panel))
        .shadow(color: .black.opacity(0.2), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tourCard")
    }
}
