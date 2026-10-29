import SwiftUI

/// Light, dark, or whatever the phone uses. Kept on this phone.
enum Appearance: String, CaseIterable, Identifiable {
    case system = "Device"
    case light = "Light"
    case dark = "Dark"

    static let storageKey = "appearance"

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
