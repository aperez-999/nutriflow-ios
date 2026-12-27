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

/// The app's text size, as a factor on every NutriFlow font, on top of the iPhone's own size
/// (Settings, Display & Brightness, Text Size). A factor rather than a step of the phone's
/// size: steps have a floor, so on a phone already set small, "Smaller" would change nothing.
/// Kept on this phone.
enum TextSize: String, CaseIterable, Identifiable {
    case smaller = "Smaller"
    case standard = "Default"
    case larger = "Larger"

    static let storageKey = "textSize"

    var id: String { rawValue }

    /// About two points of body text either way, and the big numbers with it.
    var scale: CGFloat {
        switch self {
        case .smaller: 0.88
        case .standard: 1
        case .larger: 1.14
        }
    }
}

/// The day weeks start on in the day strip and the rhythm card. Kept on this phone.
enum WeekStart: String, CaseIterable, Identifiable {
    case monday = "Monday"
    case sunday = "Sunday"

    static let storageKey = "weekStart"

    var id: String { rawValue }

    /// Its number in the Gregorian calendar, where Sunday is 1 and Monday 2.
    private var weekday: Int { self == .sunday ? 1 : 2 }

    /// The first day of the week that `day` is in.
    func start(of day: DayKey, calendar: Calendar = .current) -> DayKey {
        let weekday = calendar.component(.weekday, from: day.startDate(calendar: calendar))
        return day.adding(days: -((weekday - self.weekday + 7) % 7), calendar: calendar)
    }

    /// One letter per day, in order from this start.
    var initials: [String] {
        self == .sunday ? ["S", "M", "T", "W", "T", "F", "S"] : ["M", "T", "W", "T", "F", "S", "S"]
    }
}

extension View {
    /// The text size chosen in Settings, for every `nfFont` below.
    func appTextSize() -> some View { modifier(AppTextSize()) }
}

private struct AppTextSize: ViewModifier {
    @AppStorage(TextSize.storageKey) private var choice = TextSize.standard

    func body(content: Content) -> some View {
        content.environment(\.textScale, choice.scale)
    }
}

/// Today's fuel line: what's been eaten against the target, or what's left. Kept on this phone.
enum TodayCalories: String, CaseIterable, Identifiable {
    case eaten = "Eaten"
    case left = "Left"

    static let storageKey = "today.calories"

    var id: String { rawValue }
}

/// How cards sit on the page: a soft fill, or the fill with a thin outline, which some find
/// easier to see in dark mode. Kept on this phone.
enum CardStyle: String, CaseIterable, Identifiable {
    case soft = "Soft"
    case outlined = "Outlined"

    static let storageKey = "cardStyle"

    var id: String { rawValue }
}

/// The tab the app opens on. Kept on this phone.
enum StartTab: String, CaseIterable, Identifiable {
    case today = "Today"
    case fuel = "Fuel"
    case coach = "Coach"

    static let storageKey = "startTab"

    var id: String { rawValue }
}

/// The short intro, played once: the first time the app is opened on this phone.
enum Intro {
    static let seenKey = "introSeen"
}

/// How many cups of water a day the bottle fills toward. Kept on this phone.
enum WaterGoal {
    static let storageKey = "waterGoal"
    static let standard = 8
    static let options = [6, 8, 10, 12]
}

/// Whether the app suggests what to eat: Up next on Today, the next meal's amounts on Fuel, and
/// an amount that fits today when logging. Kept on this phone; on unless switched off.
enum Suggestions {
    static let storageKey = "suggestions"
}
