import SwiftUI

/// The short tour of Today, once, right after the welcome: a light on three things, a line each.
enum Tour {
    static func key(_ userID: String) -> String { "tour.\(userID)" }

    /// Called as the welcome ends; Today shows the tour once it has loaded.
    static func start(for userID: String, defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key(userID))
    }

    enum Stop: Int, CaseIterable, Hashable {
        case checkIn, log, day

        var text: String {
            switch self {
            case .checkIn: "Each morning, tap how you feel. Today plans a session around it."
            case .log: "Log your next meal here. The + has photos, barcodes and workouts."
            case .day: "Your day in three lines. Tap one to open it, and add water with +."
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
    private var stops: [Tour.Stop] { Tour.Stop.allCases.filter { anchors[$0] != nil } }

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
