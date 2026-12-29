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
    @State private var lock = AppLock()
    @AppStorage(AppLock.enabledKey) private var lockOn = false
    @Environment(\.scenePhase) private var scenePhase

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
            // And the app lock starts off.
            UserDefaults.standard.removeObject(forKey: AppLock.enabledKey)
            // And the preferences, and the Fuel summary's choices, are the defaults.
            for key in [Appearance.storageKey, AppTheme.storageKey, TextSize.storageKey, WeekStart.storageKey,
                        TodayCalories.storageKey, CardStyle.storageKey, SessionTime.storageKey, FavoriteFoods.storageKey, Experiment.storageKey, "foodHistoryTab", StartTab.storageKey,
                        Intro.seenKey, FuelNutrient.storageKey, "fuel.summaryPage", Suggestions.storageKey, WaterGoal.storageKey,
                        RestClock.currentKey, RestClock.lengthsKey, NotebookSheet.unsavedKey, SessionDraft.storageKey] {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        // UI tests start straight in the app, or hold the intro to look at it.
        _showsIntro = State(initialValue: !CommandLine.arguments.contains("-skipIntro") && !Self.introSeen)
        _holdsIntro = State(initialValue: CommandLine.arguments.contains("-holdIntro"))
        #else
        _showsIntro = State(initialValue: !Self.introSeen)
        #endif
        _store = State(initialValue: SessionStore())
        // The notification center holds its delegate weakly; the state keeps it alive.
        let router = NotificationRouter()
        _notifications = State(initialValue: router)
        UNUserNotificationCenter.current().delegate = router
    }

    private static var introSeen: Bool { UserDefaults.standard.bool(forKey: Intro.seenKey) }

    private func endIntro() {
        UserDefaults.standard.set(true, forKey: Intro.seenKey)
        withAnimation(.easeOut(duration: 0.35)) { showsIntro = false }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootView()
                    .environment(store)
                    .environment(notifications)
                    .environment(\.introPlaying, showsIntro)
                // Signed in with the lock on: covered while away (the app switcher shows this,
                // not the day), and locked once it has left the screen.
                if store.user != nil, lockOn, lock.isLocked || scenePhase != .active {
                    LockScreen(lock: lock)
                        .transition(.opacity)
                        .zIndex(0.5)
                }
                if showsIntro {
                    LaunchIntro(holds: holdsIntro, onFinish: endIntro)
                        .transition(.opacity)
                        .zIndex(1)
                }
            }
            .preferredColorScheme(Appearance(rawValue: appearance)?.colorScheme)
            .toastHost()
            .themeAccent()
            .appTextSize()
            .environment(lock)
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: lock.lockIfEnabled()
                case .active: if lock.isLocked, store.user != nil { Task { await lock.unlock() } }
                default: break
                }
            }
            .task {
                if lock.isLocked, store.user != nil { await lock.unlock() }
            }
        }
    }
}
