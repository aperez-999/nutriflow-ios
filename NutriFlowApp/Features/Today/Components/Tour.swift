import SwiftUI

/// A short tour of each tab, once, the first time it's opened after the welcome: a light on two
/// or three things, a line each.
enum Tour {
    enum Screen: String, CaseIterable {
        case today, fuel, train, coach

        /// Its stops, in order.
        var stops: [Stop] { Stop.allCases.filter { $0.screen == self } }
    }

    static func key(_ screen: Screen, _ userID: String) -> String {
        screen == .today ? "tour.\(userID)" : "tour.\(screen.rawValue).\(userID)"
    }

    /// Called as the welcome ends; each tab shows its tour the first time it's opened.
    static func start(for userID: String, defaults: UserDefaults = .standard) {
        for screen in Screen.allCases { defaults.set(true, forKey: key(screen, userID)) }
    }

    enum Stop: Int, CaseIterable, Hashable {
        case checkIn, log, day
        case fuelDays, fuelTotals, fuelMeals
        case trainLog, trainToday
        case coachStarters, coachAsk

        var screen: Screen {
            switch self {
            case .checkIn, .log, .day: .today
            case .fuelDays, .fuelTotals, .fuelMeals: .fuel
            case .trainLog, .trainToday: .train
            case .coachStarters, .coachAsk: .coach
            }
        }

        var text: String {
            switch self {
            case .checkIn: "Each morning, tap how you feel. Today plans a session around it."
            case .log: "Log your next meal here. The + has photos, barcodes and workouts."
            case .day: "Your day in three lines. Tap one to open it, and add water with +."
            case .fuelDays: "Tap a day to see what you ate. The date opens a calendar."
            case .fuelTotals: "What’s eaten and what’s left. Tap to change your targets."
            case .fuelMeals: "Each meal’s foods. Press and hold one to edit, move or delete it."
            case .trainLog: "Write or say a workout here, the way you’d jot it down."
            case .trainToday: "Today’s session. It moves to today if you miss a day."
            case .coachStarters: "A few ways to start, from how your day is going."
            case .coachAsk: "Or ask anything. The coach reads your food, training and sleep."
            }
        }
    }
}

/// Where each stop is on the page.
struct TourAnchors: PreferenceKey {
    static let defaultValue: [Tour.Stop: Anchor<CGRect>] = [:]
    static func reduce(value: inout [Tour.Stop: Anchor<CGRect>], nextValue: () -> [Tour.Stop: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks this view as a stop on the tour.
    func tourStop(_ stop: Tour.Stop) -> some View {
        anchorPreference(key: TourAnchors.self, value: .bounds) { [stop: $0] }
            .id(stop)
    }
}

/// The page dimmed around the stop, and a card with its line. A tap anywhere goes on.
struct TourOverlay: View {
    let anchors: [Tour.Stop: Anchor<CGRect>]
    @Binding var stop: Tour.Stop?
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The stops that are on the page, in order.
    private var stops: [Tour.Stop] { Tour.Stop.allCases.filter { anchors[$0] != nil && $0.screen == stop?.screen } }

    var body: some View {
        GeometryReader { proxy in
            if let stop, let anchor = anchors[stop] {
                let hole = proxy[anchor].insetBy(dx: -8, dy: -8)
                let below = hole.maxY + 180 < proxy.size.height
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.62)
                        .mask {
                            Rectangle()
                                .overlay {
                                    RoundedRectangle(cornerRadius: Radius.panel + 4, style: .continuous)
                                        .frame(width: hole.width, height: hole.height)
                                        .position(x: hole.midX, y: hole.midY)
                                        .blendMode(.destinationOut)
                                }
                                .compositingGroup()
                        }
                        .contentShape(.rect)
                        .onTapGesture(perform: advance)
                        .accessibilityHidden(true)

                    card(stop)
                        .frame(width: min(proxy.size.width - 2 * Space.page, 420))
                        .position(x: proxy.size.width / 2,
                                  y: below ? hole.maxY + 16 + 70 : hole.minY - 16 - 70)
                }
                .animation(reduceMotion ? .easeOut(duration: 0.2) : .nfExpand, value: stop)
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    private func card(_ stop: Tour.Stop) -> some View {
        let index = stops.firstIndex(of: stop) ?? 0
        let last = index == stops.count - 1
        return VStack(alignment: .leading, spacing: 14) {
            Text(stop.text)
                .nfFont(.body)
                .foregroundStyle(.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("tourText")
            HStack {
                Text("\(index + 1) of \(stops.count)")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
                Spacer()
                if !last {
                    Button("Skip", action: onEnd)
                        .nfFont(.label)
                        .foregroundStyle(.inkMuted)
                        .frame(minHeight: 44)
                        .padding(.trailing, 12)
                        .accessibilityIdentifier("tourSkip")
                }
                Button(last ? "Got it" : "Next", action: advance)
                    .nfFont(.label)
                    .foregroundStyle(.onInk)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                    .background(.ink, in: .capsule)
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("tourNext")
            }
        }
        .padding(Space.inset)
        .background(.themeSurface, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(.border))
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    private func advance() {
        guard let stop, let index = stops.firstIndex(of: stop), index + 1 < stops.count else { return onEnd() }
        self.stop = stops[index + 1]
    }
}

extension View {
    /// The screen's tour, the first time it's shown after the welcome, once `ready`: the page
    /// dimmed around each stop in turn, scrolled to it, with the tab bar out of the way.
    func tour(_ screen: Tour.Screen, userID: String, ready: Bool) -> some View {
        modifier(TourHost(screen: screen, ready: ready, pending: AppStorage(wrappedValue: false, Tour.key(screen, userID))))
    }
}

private struct TourHost: ViewModifier {
    let screen: Tour.Screen
    let ready: Bool
    @AppStorage var pending: Bool
    @State private var stop: Tour.Stop?

    init(screen: Tour.Screen, ready: Bool, pending: AppStorage<Bool>) {
        self.screen = screen
        self.ready = ready
        _pending = pending
    }

    func body(content: Content) -> some View {
        ScrollViewReader { scroller in
            content
                .overlayPreferenceValue(TourAnchors.self) { anchors in
                    if stop != nil {
                        TourOverlay(anchors: anchors, stop: $stop) {
                            withAnimation(.nfBase) { stop = nil }
                            pending = false
                        }
                    }
                }
                .onChange(of: stop) { _, stop in
                    guard let stop else { return }
                    withAnimation(.nfExpand) { scroller.scrollTo(stop, anchor: .center) }
                }
                .task(id: pending && ready) {
                    guard pending, ready, stop == nil else { return }
                    // Once the screen has settled in.
                    try? await Task.sleep(for: .milliseconds(700))
                    guard !Task.isCancelled else { return }
                    withAnimation(.nfBase) { stop = screen.stops.first }
                }
        }
        .toolbar(stop == nil ? .visible : .hidden, for: .tabBar)
    }
}
