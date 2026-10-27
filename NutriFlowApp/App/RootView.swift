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

/// The four tabs, and the stores behind them for as long as the account stays signed in.
private struct SignedInView: View {
    enum Tab: Hashable { case today, fuel, coach, library }

    let user: User
    @State private var today: TodayStore
    @State private var library: LibraryStore
    @State private var coach: CoachStore
    @State private var tab = Tab.today

    init(session: SessionStore, user: User) {
        self.user = user
        let library = LibraryStore(session: session)
        _today = State(initialValue: TodayStore(session: session))
        _library = State(initialValue: library)
        _coach = State(initialValue: CoachStore(session: session, library: library))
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
            LibraryView(user: user)
                .tabItem { Label("Library", systemImage: "books.vertical") }
                .tag(Tab.library)
        }
        .tint(.ink)
        .environment(today)
        .environment(library)
        .environment(coach)
        .sensoryFeedback(.selection, trigger: tab)
    }
}

/// The account menu every tab shows at the top right: who is signed in, and signing out.
struct AccountMenu: ToolbarContent {
    @Environment(SessionStore.self) private var session
    let user: User
    var extraItems: [(title: String, systemImage: String, action: () -> Void)] = []

    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Account", systemImage: "person.crop.circle") {
                Text(user.email)
                ForEach(extraItems.indices, id: \.self) { index in
                    let item = extraItems[index]
                    Button(item.title, systemImage: item.systemImage, action: item.action)
                }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    session.signOut()
                }
            }
            .tint(.ink)
        }
    }
}
