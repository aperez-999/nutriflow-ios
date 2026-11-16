import SwiftUI

enum AuthRoute: Hashable {
    case logIn(email: String?)
    case signUp
    case forgotPassword(email: String)
    case googleSignUp(GoogleSignUpOffer)
}

/// Welcome → log in / sign up / forgot password. A returning user on this device (or one whose
/// session ended) opens straight on log in, with the welcome screen one step back.
struct AuthFlow: View {
    @Environment(SessionStore.self) private var store
    @State private var path: [AuthRoute] = []

    var body: some View {
        NavigationStack(path: $path) {
            WelcomeView(
                onSignUp: { path.append(.signUp) },
                onLogIn: { path.append(.logIn(email: nil)) }
            )
            .navigationDestination(for: AuthRoute.self) { route in
                switch route {
                case .logIn(let email):
                    LogInView(
                        prefilledEmail: email,
                        onSignUp: { path = [.signUp] },
                        onForgotPassword: { path.append(.forgotPassword(email: $0)) },
                        onGoogleSignUp: { path.append(.googleSignUp($0)) }
                    )
                case .signUp:
                    SignUpView(onLogIn: { path = [.logIn(email: $0)] }, onGoogleSignUp: { path.append(.googleSignUp($0)) })
                case .googleSignUp(let offer):
                    GoogleSignUpView(offer: offer, onLogIn: { path = [.logIn(email: $0)] })
                case .forgotPassword(let email):
                    ForgotPasswordView(email: email, onDone: { path.removeLast() })
                }
            }
        }
        .tint(.ink)
        .onAppear {
            if store.remembered != nil || store.sessionEnded {
                path = [.logIn(email: nil)]
            }
        }
    }
}

/// Shared layout of the auth screens: a big title, one line on why, the form, and a footer.
struct AuthScreen<Content: View, Footer: View>: View {
    let title: String
    let description: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .nfFont(.title)
                        .foregroundStyle(.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(description)
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                }
                content
                footer
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
            }
            .padding(.horizontal, Space.page)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.canvas)
        .navigationBarTitleDisplayMode(.inline)
    }
}
