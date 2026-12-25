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

/// Taps and buzzes on saves, choices and errors. On unless switched off. Kept on this phone.
enum Haptics {
    static let storageKey = "haptics"
}

extension View {
    /// `sensoryFeedback`, unless haptics are off in Settings.
    func haptic<T: Equatable>(_ feedback: SensoryFeedback, trigger: T,
                              condition: @escaping (T, T) -> Bool = { _, _ in true }) -> some View {
        modifier(HapticFeedback(feedback: feedback, trigger: trigger, condition: condition))
    }
}

private struct HapticFeedback<T: Equatable>: ViewModifier {
    @AppStorage(Haptics.storageKey) private var isOn = true
    let feedback: SensoryFeedback
    let trigger: T
    let condition: (T, T) -> Bool

    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { old, new in isOn && condition(old, new) }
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

/// Animations in the app (rings drawing, numbers counting, cards sliding in), and the short
/// intro when the app opens. Both on unless switched off; the iPhone's Reduce Motion still
/// counts either way. Kept on this phone.
enum Motion {
    static let animationsKey = "animations"
    static let introKey = "launchIntro"
}

extension View {
    /// Turns off the app's animations when they are off in Settings.
    func appAnimations() -> some View { modifier(AppAnimations()) }
}

private struct AppAnimations: ViewModifier {
    @AppStorage(Motion.animationsKey) private var isOn = true

    func body(content: Content) -> some View {
        content.transaction { transaction in
            if !isOn {
                transaction.animation = nil
                transaction.disablesAnimations = true
            }
        }
    }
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
