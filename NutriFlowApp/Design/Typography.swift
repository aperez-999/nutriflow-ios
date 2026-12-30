import CoreText
import SwiftUI

/// NutriFlow's two typefaces, the same as the website (DESIGN.md): Big Shoulders for display
/// text and every big number, Schibsted Grotesk for everything else. Every size scales with
/// Dynamic Type and with Settings → Text size (`textScale`), so set them with `nfFont`.
/// `monospacedDigit` is for Big Shoulders and whole numbers: in Schibsted it widens commas and
/// periods too.
struct NFFont: Hashable {
    let name: String
    let size: CGFloat
    let relativeTo: Font.TextStyle

    static let display = NFFont(name: bigShoulders, size: 46, relativeTo: .largeTitle)
    static let title = NFFont(name: bigShoulders, size: 36, relativeTo: .title)
    static let figure = NFFont(name: bigShoulders, size: 40, relativeTo: .title)
    static let headline = NFFont(name: "SchibstedGrotesk-SemiBold", size: 17, relativeTo: .headline)
    static let body = NFFont(name: "SchibstedGrotesk-Regular", size: 17, relativeTo: .body)
    static let label = NFFont(name: "SchibstedGrotesk-SemiBold", size: 15, relativeTo: .subheadline)
    static let caption = NFFont(name: "SchibstedGrotesk-Medium", size: 13, relativeTo: .footnote)

    /// A Big Shoulders number at its own size, for rings and stat figures.
    static func number(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> NFFont {
        NFFont(name: bigShoulders, size: size, relativeTo: style)
    }

    private static let bigShoulders = "BigShoulders-ExtraBold"

    func font(scale: CGFloat) -> Font {
        .custom(name, size: (size * scale).rounded(), relativeTo: relativeTo)
    }
}

extension EnvironmentValues {
    /// Settings → Text size, as a factor on every NutriFlow font. Set once at the root.
    @Entry var textScale: CGFloat = 1
}

extension View {
    /// One of NutriFlow's fonts at the text size chosen in Settings.
    func nfFont(_ font: NFFont) -> some View {
        modifier(NFFontModifier(font: font))
    }
}

private struct NFFontModifier: ViewModifier {
    @Environment(\.textScale) private var scale
    let font: NFFont

    func body(content: Content) -> some View {
        content.font(font.font(scale: scale))
    }
}

extension Font {
    /// Registers the bundled font files with this process. Called once at launch.
    static func registerNutriFlowFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }
}
