import SwiftUI
import UserNotifications

@main
struct NutriFlow: App {
    @State private var store: SessionStore
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system.rawValue
    /// The launch intro plays once per cold launch, over the app as it loads.
    @State private var showsIntro = true
    @State private var holdsIntro = false
    @State private var notifications: NotificationRouter

    init() {
        Font.registerNutriFlowFonts()
        #if DEBUG
        if CommandLine.arguments.contains("-resetSession") {
            SessionStore.clearSavedState()
            // As on a fresh install, Apple Health starts off.
            UserDefaults.standard.removeObject(forKey: AppleHealth.connectedKey)
            // And reminders start off.
            for reminder in Reminder.allCases {
                UserDefaults.standard.removeObject(forKey: reminder.enabledKey)
            }
        }
        // UI tests start straight in the app, or hold the intro to look at it.
        _showsIntro = State(initialValue: !CommandLine.arguments.contains("-skipIntro"))
        _holdsIntro = State(initialValue: CommandLine.arguments.contains("-holdIntro"))
        #endif
        _store = State(initialValue: SessionStore())
        // The notification center holds its delegate weakly; the state keeps it alive.
        let router = NotificationRouter()
        _notifications = State(initialValue: router)
        UNUserNotificationCenter.current().delegate = router
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(store)
                    .environment(notifications)
                    .environment(\.introPlaying, showsIntro)
                if showsIntro {
                    LaunchIntro(holds: holdsIntro) { withAnimation(.easeOut(duration: 0.35)) { showsIntro = false } }
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
        }
    }
}
