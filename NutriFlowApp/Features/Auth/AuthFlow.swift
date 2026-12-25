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
/// Log in and sign up open on the wordmark and a line of a sample day, as the welcome does.
struct AuthScreen<Content: View, Footer: View>: View {
    let title: String
    let description: String
    var showsSample = false
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if showsSample {
                    VStack(alignment: .leading, spacing: 16) {
                        Wordmark()
                        SampleLine()
                    }
                }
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
        .themedBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One line of the welcome's sample day at a time, said and then kept, turning over every few
/// seconds. With Reduce Motion the lines fade.
struct SampleLine: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        let line = SamplePage.lines[index]
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: line.flow.icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(line.flow.text)
                .frame(width: 18)
            Text(line.said)
                .nfFont(.body)
                .foregroundStyle(.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            Text(line.kept)
                .nfFont(.label)
                .foregroundStyle(line.flow.text)
                .lineLimit(1)
        }
        .id(index)
        .transition(reduceMotion ? .opacity : .push(from: .bottom))
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, minHeight: 52)
        .clipped()
        .background(.themeSurface, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(.border))
        .accessibilityHidden(true)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.4))
                guard !Task.isCancelled else { return }
                withAnimation(.nfBase) { index = (index + 1) % SamplePage.lines.count }
            }
        }
    }
}
