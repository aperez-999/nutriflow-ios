import CoreText
import SwiftUI

/// NutriFlow's two typefaces, the same as the website (DESIGN.md): Big Shoulders for display
/// text and every big number, Schibsted Grotesk for everything else. Both scale with Dynamic Type.
extension Font {
    static let nfHero = custom("BigShoulders-ExtraBold", size: 64, relativeTo: .largeTitle)
    static let nfDisplay = custom("BigShoulders-ExtraBold", size: 46, relativeTo: .largeTitle)
    static let nfTitle = custom("BigShoulders-ExtraBold", size: 36, relativeTo: .title)
    static let nfFigure = custom("BigShoulders-ExtraBold", size: 40, relativeTo: .title)
    static let nfHeadline = custom("SchibstedGrotesk-Bold", size: 17, relativeTo: .headline)
    static let nfBody = custom("SchibstedGrotesk-Regular", size: 17, relativeTo: .body)
    static let nfLabel = custom("SchibstedGrotesk-SemiBold", size: 15, relativeTo: .subheadline)
    static let nfCaption = custom("SchibstedGrotesk-Medium", size: 13, relativeTo: .footnote)

    /// Registers the bundled font files with this process. Called once at launch.
    static func registerNutriFlowFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        CTFontManagerRegisterFontURLs(urls as CFArray, .process, true, nil)
    }
}
