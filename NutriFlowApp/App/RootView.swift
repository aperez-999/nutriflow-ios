import SwiftUI

/// Signed in: Today. Signed out: the welcome and log-in screens.
struct RootView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        Group {
            if let user = store.user {
                TodayView(user: user)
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
