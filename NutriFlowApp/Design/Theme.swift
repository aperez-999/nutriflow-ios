import SwiftUI

/// A theme colors the whole app, in light and dark: a wash over every main screen, strongest at
/// the top, cards faintly tinted, a faint pattern of its own, and an accent for buttons,
/// selections, switches and the tab bar. Seasonal themes can be picked only in their season and
/// go back to Plain once it's over. Kept on this phone.
enum AppTheme: String, CaseIterable, Identifiable {
    case plain = "Plain"
    case dawn = "Dawn"
    case ocean = "Ocean"
    case forest = "Forest"
    case dusk = "Dusk"
    case halloween = "Halloween"
    case holiday = "Holiday"
    case valentine = "Valentine’s"

    static let storageKey = "theme"

    var id: String { rawValue }

    /// The season it can be picked in, as (month, day) to (month, day), inclusive; nil all year.
    var season: (from: (Int, Int), to: (Int, Int))? {
        switch self {
        case .halloween: ((10, 1), (10, 31))
        case .holiday: ((12, 1), (1, 6))
        case .valentine: ((2, 1), (2, 14))
        default: nil
        }
    }

    func isAvailable(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let season else { return true }
        let parts = calendar.dateComponents([.month, .day], from: date)
        let today = (parts.month ?? 1) * 100 + (parts.day ?? 1)
        let from = season.from.0 * 100 + season.from.1
        let to = season.to.0 * 100 + season.to.1
        // A season can run over New Year (Holiday: Dec 1 to Jan 6).
        return from <= to ? (from...to).contains(today) : today >= from || today <= to
    }

    /// The themes to offer today: the year-round ones, then any in season.
    static func available(on date: Date = .now) -> [AppTheme] {
        allCases.filter { $0.isAvailable(on: date) }
    }

    /// The theme in use: the one picked, unless its season is over.
    static func current(_ raw: String, on date: Date = .now) -> AppTheme {
        let theme = AppTheme(rawValue: raw) ?? .plain
        return theme.isAvailable(on: date) ? theme : .plain
    }

    var isSeasonal: Bool { season != nil }

    /// Two colors, top-leading to top-trailing; empty for Plain.
    var colors: [Color] {
        switch self {
        case .plain: []
        case .dawn: [Color(red: 1.0, green: 0.62, blue: 0.45), Color(red: 1.0, green: 0.82, blue: 0.5)]
        case .ocean: [Color(red: 0.2, green: 0.55, blue: 0.95), Color(red: 0.3, green: 0.85, blue: 0.85)]
        case .forest: [Color(red: 0.2, green: 0.65, blue: 0.4), Color(red: 0.6, green: 0.8, blue: 0.35)]
        case .dusk: [Color(red: 0.45, green: 0.35, blue: 0.9), Color(red: 0.9, green: 0.45, blue: 0.75)]
        case .halloween: [Color(red: 1.0, green: 0.5, blue: 0.1), Color(red: 0.45, green: 0.2, blue: 0.6)]
        case .holiday: [Color(red: 0.8, green: 0.15, blue: 0.2), Color(red: 0.1, green: 0.55, blue: 0.3)]
        case .valentine: [Color(red: 0.95, green: 0.35, blue: 0.55), Color(red: 1.0, green: 0.65, blue: 0.7)]
        }
    }

    /// The theme's accent: buttons, selections, switches and the tab bar. Deep enough for white
    /// text on it in light mode, and a step brighter in dark mode so it stands off the dark
    /// canvas. Nil for Plain, which keeps ink.
    var accent: Color? {
        let (light, dark): ((Double, Double, Double), (Double, Double, Double))
        switch self {
        case .plain: return nil
        case .dawn: (light, dark) = ((0.82, 0.36, 0.18), (0.93, 0.47, 0.28))
        case .ocean: (light, dark) = ((0.11, 0.44, 0.86), (0.25, 0.55, 0.95))
        case .forest: (light, dark) = ((0.12, 0.5, 0.31), (0.2, 0.6, 0.38))
        case .dusk: (light, dark) = ((0.44, 0.32, 0.86), (0.55, 0.45, 0.95))
        case .halloween: (light, dark) = ((0.84, 0.38, 0.04), (0.92, 0.47, 0.1))
        case .holiday: (light, dark) = ((0.75, 0.12, 0.18), (0.86, 0.22, 0.26))
        case .valentine: (light, dark) = ((0.85, 0.25, 0.46), (0.92, 0.36, 0.55))
        }
        return Self.adaptive(light: light, dark: dark)
    }

    /// A color for light and dark. Built outside the main actor: SwiftUI resolves colors on its
    /// rendering thread, where a main-actor closure would trap.
    nonisolated private static func adaptive(light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        Color(UIColor { traits in
            let (r, g, b) = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: r, green: g, blue: b, alpha: 1)
        })
    }

    /// The faint pattern scattered over the top of each screen.
    var pattern: String? {
        switch self {
        case .plain: nil
        case .dawn: "sun.max.fill"
        case .ocean: "water.waves"
        case .forest: "leaf.fill"
        case .dusk: "moon.fill"
        case .halloween: "moon.stars.fill"
        case .holiday: "snowflake"
        case .valentine: "heart.fill"
        }
    }

    /// The faint color over cards, so they belong to the theme.
    var cardTint: Color? { colors.first }
}

/// A main screen's background: the canvas, with the theme's wash at the top.
struct ThemedCanvas: View {
    @AppStorage(AppTheme.storageKey) private var raw = AppTheme.plain.rawValue
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let theme = AppTheme.current(raw)
        let dark = colorScheme == .dark
        ZStack(alignment: .top) {
            Color.canvas
            if !theme.colors.isEmpty {
                // The whole screen takes the theme, strongest at the top.
                LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    .opacity(dark ? 0.16 : 0.1)
                LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .topTrailing)
                    .opacity(dark ? 0.42 : 0.34)
                    .frame(height: 460)
                    .mask(LinearGradient(colors: [.black, .black.opacity(0.45), .clear], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity)
            }
            if let pattern = theme.pattern {
                SeasonPattern(symbol: pattern, color: theme.colors.first ?? .ink)
                    .frame(height: 260)
                    .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                    .transition(.opacity)
            }
        }
        // One flat layer, drawn once, instead of gradients and masks blended under every scroll.
        .drawingGroup()
        .ignoresSafeArea()
        .animation(.nfBase, value: raw)
        .accessibilityHidden(true)
    }
}

/// A few small symbols scattered across the top, always in the same places.
private struct SeasonPattern: View {
    let symbol: String
    let color: Color
    private static let spots: [(x: CGFloat, y: CGFloat, size: CGFloat, angle: Double)] = [
        (0.08, 0.18, 14, -12), (0.27, 0.42, 10, 8), (0.46, 0.12, 12, 20), (0.63, 0.36, 16, -6),
        (0.82, 0.16, 11, 14), (0.93, 0.48, 13, -18), (0.15, 0.7, 9, 10), (0.74, 0.72, 10, -10),
    ]

    var body: some View {
        GeometryReader { proxy in
            ForEach(Array(Self.spots.enumerated()), id: \.offset) { _, spot in
                Image(systemName: symbol)
                    .font(.system(size: spot.size))
                    .foregroundStyle(color.opacity(0.35))
                    .rotationEffect(.degrees(spot.angle))
                    .position(x: proxy.size.width * spot.x, y: proxy.size.height * spot.y)
            }
        }
    }
}

extension View {
    /// A bar pinned under a screen's content, such as a sheet's main button or the coach's
    /// composer. On iOS 26 the content softens under it and the theme shows through; before,
    /// it sits on the plain canvas.
    @ViewBuilder func pinnedBottomBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom) { bar() }
        } else {
            safeAreaInset(edge: .bottom) { bar().background(.canvas) }
        }
    }

    /// The canvas with the theme's wash behind a main screen.
    func themedBackground() -> some View {
        background { ThemedCanvas() }
    }

    /// Hands the theme's accent to everything inside: `.tint` for system controls, and
    /// `themeAccent` for the app's own filled controls.
    func themeAccent() -> some View {
        modifier(ThemeAccentModifier())
    }

    /// Filled with the accent (ink without a theme) and text that reads on it; when `isOn` is
    /// false, the off fill and text instead.
    func accentFill(_ shape: some Shape, isOn: Bool = true, offText: Color = .ink, offFill: Color = .surface) -> some View {
        modifier(AccentFill(shape: AnyShape(shape), isOn: isOn, offText: offText, offFill: offFill))
    }
}

private struct ThemeAccentModifier: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var raw = AppTheme.plain.rawValue

    func body(content: Content) -> some View {
        let accent = AppTheme.current(raw).accent
        content
            .environment(\.themeAccent, accent)
            .tint(accent ?? .ink)
    }
}

private struct AccentFill: ViewModifier {
    @Environment(\.themeAccent) private var accent
    let shape: AnyShape
    let isOn: Bool
    let offText: Color
    let offFill: Color

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isOn ? Color.onAccent(accent) : offText)
            .background(isOn ? accent ?? .ink : offFill, in: shape)
    }
}

extension EnvironmentValues {
    /// The theme's accent; nil for Plain, where filled controls stay ink.
    @Entry var themeAccent: Color? = nil
}

extension Color {
    /// Text on an accent fill: white on a theme's color, the inverse of ink on ink.
    static func onAccent(_ accent: Color?) -> Color { accent == nil ? .onInk : .white }
}

/// The themes as swatches, the one in use ringed. Seasonal ones appear in their season.
struct ThemePicker: View {
    @Binding var selection: String

    var body: some View {
        let current = AppTheme.current(selection)
        VStack(alignment: .leading, spacing: 12) {
            Text("Theme")
                .nfFont(.label)
                .foregroundStyle(.ink)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(AppTheme.available()) { theme in
                        Button {
                            selection = theme.rawValue
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    Circle()
                                        .fill(theme.colors.isEmpty
                                              ? AnyShapeStyle(Color.surfaceMuted)
                                              : AnyShapeStyle(LinearGradient(colors: theme.colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                                    if let pattern = theme.pattern {
                                        Image(systemName: pattern)
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .overlay(Circle().strokeBorder(theme.accent ?? .ink, lineWidth: theme == current ? 2 : 0).padding(-4))
                                Text(theme.rawValue)
                                    .nfFont(.caption)
                                    .foregroundStyle(theme == current ? .ink : .inkMuted)
                            }
                            .padding(.vertical, 4)
                            .frame(minWidth: 56)
                        }
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel(theme.isSeasonal ? "\(theme.rawValue), for a limited time" : theme.rawValue)
                        .accessibilityAddTraits(theme == current ? .isSelected : [])
                        .accessibilityIdentifier("theme-\(theme)")
                    }
                }
                .padding(.horizontal, 4)
            }
            .scrollClipDisabled()
            if current.isSeasonal {
                Text("Seasonal. Back to Plain when the season ends.")
                    .nfFont(.caption)
                    .foregroundStyle(.inkMuted)
            }
        }
        .haptic(.selection, trigger: selection)
        .animation(.nfBase, value: selection)
    }
}
