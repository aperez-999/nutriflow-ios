import SwiftUI

/// The first look at Today: three stops, each a spotlight on the real thing with one line about
/// it. Shown once per account, after the welcome.
enum TourStop: Int, CaseIterable {
    case checkIn, readiness, logMeal

    var title: String {
        switch self {
        case .checkIn: "Your next step"
        case .readiness: "Why the day is what it is"
        case .logMeal: "Everything else is under +"
        }
    }

    var line: String {
        switch self {
        case .checkIn: "This button is always the next thing to do. Each morning it’s the check-in: two taps that set your day."
        case .readiness: "Tap your readiness any time to see what moved it."
        case .logMeal: "Log a meal or workout, scan a barcode, or redo the check-in."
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

    /// Shows the tour over this view while `stop` is set; Next moves on. Next on the last stop
    /// calls `onFinish` (the tour of the tabs follows); Skip just ends it.
    func tour(_ stop: Binding<TourStop?>, onFinish: @escaping () -> Void = {}) -> some View {
        overlayPreferenceValue(TourAnchors.self) { anchors in
            GeometryReader { proxy in
                if let current = stop.wrappedValue, let anchor = anchors[current] {
                    TourSpotlight(stop: current, frame: proxy[anchor]) {
                        let next = TourStop(rawValue: current.rawValue + 1)
                        withAnimation(.nfBase) { stop.wrappedValue = next }
                        if next == nil { onFinish() }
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
                    .padding(.horizontal, Space.page)
                    .frame(width: proxy.size.width)
                    .offset(y: below ? hole.maxY + 14 : max(hole.minY - 186, 8))
            }
        }
        .animation(.nfBase, value: stop)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(stop.rawValue + 1) of \(TourStop.allCases.count)")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
            Text(stop.title)
                .nfFont(.headline)
                .foregroundStyle(.ink)
            Text(stop.line)
                .nfFont(.body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Skip tour", action: onEnd)
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                Spacer()
                Button("Next", action: onNext)
                    .nfFont(.label)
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

/// After Today, a card on each tab saying what it is for, on the real tab.
enum TabTourStop: Int, CaseIterable {
    case fuel, coach, library, me

    var title: String {
        switch self {
        case .fuel: "Fuel: your food diary"
        case .coach: "Coach: ask anything"
        case .library: "Library: plans and exercises"
        case .me: "Profile: you and your settings"
        }
    }

    var line: String {
        switch self {
        case .fuel: "Every meal of the day with what’s left of your calories and macros. Add food under a meal, log your weight, and see your week."
        case .coach: "A coach that knows your day, your goals and what you told it. Ask what to eat, how to train, or for a plan."
        case .library: "Plans your coach makes land here, ready to log one session or meal at a time, with an exercise library and form cues."
        case .me: "Your streak, goals, meals and body, what your coach remembers, inviting friends, and every setting behind the gear."
        }
    }
}

/// The card for one tab, above the tab bar.
struct TabTourCard: View {
    let stop: TabTourStop
    let onNext: () -> Void
    let onEnd: () -> Void

    private var isLast: Bool { stop == TabTourStop.allCases.last }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your tabs, \(stop.rawValue + 1) of \(TabTourStop.allCases.count)")
                .nfFont(.caption)
                .foregroundStyle(.inkMuted)
            Text(stop.title)
                .nfFont(.headline)
                .foregroundStyle(.ink)
            Text(stop.line)
                .nfFont(.body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                if !isLast {
                    Button("Skip", action: onEnd)
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                }
                Spacer()
                Button(isLast ? "Start using NutriFlow" : "Next", action: isLast ? onEnd : onNext)
                    .nfFont(.label)
                    .foregroundStyle(.onInk)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(.ink, in: .capsule)
                    .accessibilityIdentifier("tabTourNext")
            }
        }
        .padding(16)
        .background(.surface, in: .rect(cornerRadius: Radius.panel))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel).strokeBorder(.borderStrong))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabTourCard")
    }
}
