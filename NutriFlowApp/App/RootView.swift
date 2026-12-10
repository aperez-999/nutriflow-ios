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
        .haptic(.success, trigger: store.user?.id) { _, new in new != nil }
    }
}

/// The five tabs, and the stores behind them for as long as the account stays signed in.
/// Every store opens on this phone's cached copy and refreshes in the background, all at once,
/// so the app opens on your day and switching tabs never waits.
private struct SignedInView: View {
    enum Tab: Hashable { case today, fuel, coach, library, me }

    @Environment(SessionStore.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    @Environment(NotificationRouter.self) private var notifications
    let user: User
    @AppStorage(FavoriteFoods.storageKey) private var favorites = ""
    @State private var today: TodayStore
    @State private var library: LibraryStore
    @State private var coach: CoachStore
    @State private var tab = Tab.today
    @State private var welcoming: Bool
    @State private var tabTour: TabTourStop?

    init(session: SessionStore, user: User) {
        self.user = user
        let cache = DiskCache.forAccount(user.id)
        let library = LibraryStore(session: session, cache: cache)
        _today = State(initialValue: TodayStore(session: session, cache: cache, health: AppleHealth.isAvailable ? AppleHealth.shared : nil))
        _library = State(initialValue: library)
        _coach = State(initialValue: CoachStore(session: session, library: library, cache: cache))
        _welcoming = State(initialValue: Onboarding.needsWelcome(user.id))
        let start = UserDefaults.standard.string(forKey: StartTab.storageKey).flatMap(StartTab.init) ?? .today
        let tab: Tab = switch start {
        case .today: .today
        case .fuel: .fuel
        case .coach: .coach
        }
        _tab = State(initialValue: tab)
    }

    var body: some View {
        TabView(selection: $tab) {
            TodayView(user: user, onAsk: { ask in
                coach.pendingAsk = ask
                tab = .coach
            }) { showTab(.fuel) }
                .tabItem { Label("Today", systemImage: "sun.max") }
                .tag(Tab.today)
            FuelView(user: user)
                .tabItem { Label("Fuel", systemImage: "fork.knife") }
                .tag(Tab.fuel)
            CoachView(user: user)
                .tabItem { Label("Coach", systemImage: "bubble.left.and.text.bubble.right") }
                .tag(Tab.coach)
            LibraryView { ask in
                coach.pendingAsk = ask
                tab = .coach
            }
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(Tab.library)
            MeView(user: user)
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
                .tag(Tab.me)
        }
        .environment(today)
        .environment(library)
        .environment(coach)
        .environment(\.openDestination, OpenDestinationAction { destination in
            withAnimation(.nfBase) { tab = destination == .fuel ? .fuel : .today }
        })
        .haptic(.selection, trigger: tab)
        .overlay(alignment: .bottom) {
            if let tabTour {
                TabTourCard(stop: tabTour) {
                    showTab(TabTourStop(rawValue: tabTour.rawValue + 1))
                } onEnd: {
                    showTab(nil)
                }
                .padding(.horizontal, Space.page)
                .padding(.bottom, 96)
                .transition(.nfArrive)
            }
        }
        .fullScreenCover(isPresented: $welcoming) {
            OnboardingView(user: user) { welcoming = false }
                .environment(today)
        }
        // The account's meals, where the meal pickers and Fuel read them.
        .onChange(of: user.meals, initial: true) { _, meals in
            UserDefaults.standard.set(meals, forKey: Meal.Kind.storageKey)
        }
        .task { await refreshAll() }
        // Starred foods live on the account; this phone keeps a copy. Both sides' stars are
        // kept when they first meet, and every change after goes up.
        .task(id: user.id) {
            let merged = FavoriteFoods.names(in: favorites).union(user.favoriteFoods).sorted()
            favorites = merged.joined(separator: "\n")
            if merged != user.favoriteFoods.sorted() { try? await session.updateFavoriteFoods(merged) }
        }
        .onChange(of: favorites) { _, stored in
            let names = FavoriteFoods.names(in: stored).sorted()
            guard names != user.favoriteFoods.sorted() else { return }
            Task { try? await session.updateFavoriteFoods(names) }
        }
        // Back online: send what was logged without a connection.
        .task {
            for await _ in Connectivity.restored() { await today.sendPending() }
        }
        // Whenever anything is logged (here or on the website), the reminders are re-planned:
        // today's streak reminder goes once there is something to keep it.
        .task(id: reminderInputs) { await today.planReminders() }
        .onChange(of: notifications.opens, initial: true) { _, opens in
            guard let opens else { return }
            tab = opens == "me" ? .me : .today
            notifications.opens = nil
        }
        .onChange(of: scenePhase) { _, phase in
            // Back after a while (or on a new day): bring everything up to date, pick up a
            // workout the watch recorded while the app was closed, and re-read the account,
            // which the website may have changed (a new photo, goals, a name).
            if phase == .active {
                Task {
                    async let account: Void = session.refreshUser()
                    async let logs: Void = today.refreshIfStale()
                    _ = await (account, logs)
                    await today.sendPending()
                    await today.importFromHealth()
                }
            }
        }
    }

    /// Moves the tab tour on, showing the real tab it describes; nil ends it on Today.
    private func showTab(_ stop: TabTourStop?) {
        withAnimation(.nfBase) {
            tabTour = stop
            switch stop {
            case .fuel: tab = .fuel
            case .coach: tab = .coach
            case .library: tab = .library
            case .me: tab = .me
            case nil: tab = .today
            }
        }
    }

    private var reminderInputs: [String] {
        [String(today.meals.count), String(today.workouts.count), String(today.checkIns.count), today.today.rawValue]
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

/// Where another tab can send you (Library's "See in Fuel").
enum AppDestination { case today, fuel }

struct OpenDestinationAction {
    let action: (AppDestination) -> Void
    func callAsFunction(_ destination: AppDestination) { action(destination) }
}

extension EnvironmentValues {
    @Entry var openDestination = OpenDestinationAction { _ in }
}
