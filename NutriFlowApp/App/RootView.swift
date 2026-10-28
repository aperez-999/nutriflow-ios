import SwiftUI

/// Signed in: the app. Signed out: the welcome and log-in screens.
struct RootView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        Group {
            if let user = store.user {
                SignedInView(session: store, user: user)
                    .transition(.opacity)
            } else {
                AuthFlow()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: store.user == nil)
        .sensoryFeedback(.success, trigger: store.user?.id) { _, new in new != nil }
    }
}

/// The five tabs, and the stores behind them for as long as the account stays signed in.
/// Every store opens on this phone's cached copy and refreshes in the background, all at once,
/// so the app opens on your day and switching tabs never waits.
private struct SignedInView: View {
    enum Tab: Hashable { case today, fuel, coach, library, me }

    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    let user: User
    @State private var today: TodayStore
    @State private var library: LibraryStore
    @State private var coach: CoachStore
    @State private var tab = Tab.today

    init(session: SessionStore, user: User) {
        self.user = user
        let cache = DiskCache.forAccount(user.id)
        let library = LibraryStore(session: session, cache: cache)
        _today = State(initialValue: TodayStore(session: session, cache: cache, health: AppleHealth.isAvailable ? AppleHealth.shared : nil))
        _library = State(initialValue: library)
        _coach = State(initialValue: CoachStore(session: session, library: library, cache: cache))
    }

    var body: some View {
        TabView(selection: $tab) {
            TodayView(user: user)
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(Tab.today)
            FuelView(user: user)
                .tabItem { Label("Fuel", systemImage: "fork.knife") }
                .tag(Tab.fuel)
            CoachView(user: user)
                .tabItem { Label("Coach", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(Tab.coach)
            LibraryView()
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(Tab.library)
            MeView(user: user)
                .tabItem { Label("Me", systemImage: "person.crop.circle") }
                .tag(Tab.me)
        }
        .tint(.ink)
        .environment(today)
        .environment(library)
        .environment(coach)
        .sensoryFeedback(.selection, trigger: tab)
        .task { await refreshAll() }
        .onChange(of: scenePhase) { _, phase in
            // Back after a while (or on a new day): bring everything up to date, and pick up
            // a workout the watch recorded while the app was closed.
            if phase == .active {
                Task {
                    await today.refreshIfStale()
                    await today.importFromHealth()
                }
            }
        }
    }

    private func refreshAll() async {
        async let account: Void = session.refreshUser()
        async let logs: Void = loadToday()
        async let plans: Void = library.load()
        async let conversations: Void = coach.load()
        _ = await (account, logs, plans, conversations)
    }

    private func loadToday() async {
        await today.load()
        await today.importFromHealth()
    }
}
