import SwiftUI

/// A theme colors the whole app, in light and dark: a flat background of its own hue, cards a
/// step lighter in the same hue, and an accent for buttons, selections, switches and the tab
/// bar. No gradients. Seasonal themes can be picked only in their season and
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

    /// The background and the cards, light then dark, as RGB; nil for Plain.
    private var tones: (canvas: (light: RGB, dark: RGB), surface: (light: RGB, dark: RGB))? {
        switch self {
        case .plain: nil
        case .dawn: (((0.98, 0.95, 0.935), (0.105, 0.08, 0.07)), ((1, 0.985, 0.975), (0.155, 0.12, 0.105)))
        case .ocean: (((0.935, 0.96, 0.985), (0.055, 0.085, 0.125)), ((0.975, 0.988, 1), (0.085, 0.125, 0.175)))
        case .forest: (((0.94, 0.965, 0.94), (0.06, 0.095, 0.07)), ((0.978, 0.99, 0.978), (0.095, 0.14, 0.105)))
        case .dusk: (((0.955, 0.945, 0.985), (0.08, 0.07, 0.125)), ((0.985, 0.98, 1), (0.12, 0.105, 0.175)))
        case .halloween: (((0.975, 0.95, 0.925), (0.095, 0.07, 0.055)), ((0.995, 0.98, 0.965), (0.145, 0.105, 0.08)))
        case .holiday: (((0.97, 0.945, 0.945), (0.085, 0.06, 0.06)), ((0.995, 0.98, 0.98), (0.135, 0.09, 0.09)))
        case .valentine: (((0.985, 0.945, 0.955), (0.105, 0.065, 0.08)), ((1, 0.98, 0.985), (0.16, 0.1, 0.12)))
        }
    }

    typealias RGB = (Double, Double, Double)

    /// The flat background of every main screen; nil for Plain, which keeps the canvas.
    var canvas: Color? { tones.map { Self.adaptive(light: $0.canvas.light, dark: $0.canvas.dark) } }

    /// Cards and grouped rows, a step lighter than the background in the same hue.
    var surface: Color? { tones.map { Self.adaptive(light: $0.surface.light, dark: $0.surface.dark) } }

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

}

/// A main screen's background: the theme's flat color, or the canvas.
struct ThemedCanvas: View {
    var body: some View {
        Rectangle()
            .fill(.themeCanvas)
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

/// The theme's background color, or the plain canvas. Read from the environment, so every
/// screen and sheet follows the theme the moment it changes.
nonisolated struct ThemeCanvasStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.themeCanvas ?? Color("Canvas") }
}

/// The theme's card color, or the plain surface.
nonisolated struct ThemeSurfaceStyle: ShapeStyle {
    func resolve(in environment: EnvironmentValues) -> Color { environment.themeSurface ?? Color("Surface") }
}

extension ShapeStyle where Self == ThemeCanvasStyle {
    static var themeCanvas: ThemeCanvasStyle { ThemeCanvasStyle() }
}

extension ShapeStyle where Self == ThemeSurfaceStyle {
    static var themeSurface: ThemeSurfaceStyle { ThemeSurfaceStyle() }
}

extension View {
    /// A bar pinned under a screen's content, such as a sheet's main button or the coach's
    /// composer. On iOS 26 the content softens under it and the theme shows through; before,
    /// it sits on the plain canvas.
    @ViewBuilder func pinnedBottomBar(@ViewBuilder _ bar: () -> some View) -> some View {
        if #available(iOS 26, *) {
            safeAreaBar(edge: .bottom) { bar() }
        } else {
            safeAreaInset(edge: .bottom) { bar().background(.themeCanvas) }
        }
    }

    /// The theme's background, or the canvas, behind a main screen.
    func themedBackground() -> some View {
        background { ThemedCanvas() }
    }

    /// Hands the theme to everything inside: its background and card colors, `.tint` for
    /// system controls, and `themeAccent` for the app's own filled controls.
    func themeAccent() -> some View {
        modifier(ThemeAccentModifier())
    }

    /// Filled with the accent (ink without a theme) and text that reads on it; when `isOn` is
    /// false, the off fill and text instead.
    func accentFill(_ shape: some Shape, isOn: Bool = true, offText: Color = .ink, offFill: AnyShapeStyle = AnyShapeStyle(.themeSurface)) -> some View {
        modifier(AccentFill(shape: AnyShape(shape), isOn: isOn, offText: offText, offFill: offFill))
    }
}

private struct ThemeAccentModifier: ViewModifier {
    @AppStorage(AppTheme.storageKey) private var raw = AppTheme.plain.rawValue

    func body(content: Content) -> some View {
        let theme = AppTheme.current(raw)
        content
            .environment(\.themeAccent, theme.accent)
            .environment(\.themeCanvas, theme.canvas)
            .environment(\.themeSurface, theme.surface)
            .tint(theme.accent ?? .ink)
            .animation(.nfBase, value: raw)
    }
}

private struct AccentFill: ViewModifier {
    @Environment(\.themeAccent) private var accent
    let shape: AnyShape
    let isOn: Bool
    let offText: Color
    let offFill: AnyShapeStyle

    func body(content: Content) -> some View {
        content
            .foregroundStyle(isOn ? Color.onAccent(accent) : offText)
            .background(isOn ? AnyShapeStyle(accent ?? .ink) : offFill, in: shape)
    }
}

extension EnvironmentValues {
    /// The theme's accent; nil for Plain, where filled controls stay ink.
    @Entry var themeAccent: Color? = nil
}

/// Outside the main actor: the theme's styles read these while SwiftUI resolves colors.
nonisolated extension EnvironmentValues {
    /// The theme's background and card colors; nil for Plain.
    @Entry var themeCanvas: Color? = nil
    @Entry var themeSurface: Color? = nil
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
                                // The background, with the accent as a dot in the middle.
                                Circle()
                                    .fill(theme.canvas ?? .canvas)
                                    .overlay(Circle().strokeBorder(.border))
                                    .overlay(Circle().fill(theme.accent ?? .ink).padding(13))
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
        .sensoryFeedback(.selection, trigger: selection)
        .animation(.nfBase, value: selection)
    }
}
