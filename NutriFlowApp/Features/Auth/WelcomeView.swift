import SwiftUI

struct WelcomeView: View {
    let onSignUp: () -> Void
    let onLogIn: () -> Void

    var body: some View {
        // Everything on one screen when it fits; with large text, the same page scrolls.
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page }
        }
        .themedBackground()
        .toolbar(.hidden, for: .navigationBar)
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 24) {
            Wordmark()
                .padding(.top, 8)
                .arrive(0)

            AppDemo()
                .arrive(1)

            Spacer(minLength: 0)

            VStack(alignment: .leading, spacing: 8) {
                Text("Your day, logged in a sentence.")
                    .nfFont(.title)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Food, workouts and sleep. NutriFlow keeps the numbers and plans what’s next.")
                    .nfFont(.body)
                    .foregroundStyle(.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .arrive(2)

            VStack(spacing: 12) {
                Button("Create account", action: onSignUp)
                    .buttonStyle(InkButtonStyle())
                Button("Log in", action: onLogIn)
                    .buttonStyle(OutlineButtonStyle())
            }
            .arrive(3)
        }
        .padding(.horizontal, Space.page)
        .padding(.bottom, 12)
    }
}

#Preview {
    WelcomeView(onSignUp: {}, onLogIn: {})
}
