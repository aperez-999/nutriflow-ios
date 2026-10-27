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

/// Holds the signed-in account's stores for as long as it stays signed in.
private struct SignedInView: View {
    let user: User
    @State private var today: TodayStore

    init(session: SessionStore, user: User) {
        self.user = user
        _today = State(initialValue: TodayStore(session: session))
    }

    var body: some View {
        TodayView(user: user)
            .environment(today)
    }
}
