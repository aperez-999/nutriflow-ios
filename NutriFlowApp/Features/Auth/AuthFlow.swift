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

/// Shared layout of the auth screens: a header of its own, a big title, one line on why, the
/// form, and a footer, arriving one after another.
struct AuthScreen<Header: View, Content: View, Footer: View>: View {
    let title: String
    let description: String
    /// Header and title centered, for the screens that greet.
    var centered = false
    let header: Header
    let content: Content
    let footer: Footer

    init(title: String, description: String, centered: Bool = false,
         @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.description = description
        self.centered = centered
        self.header = header()
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: centered ? .center : .leading, spacing: 18) {
                    header
                        .arrive(0)
                    VStack(alignment: centered ? .center : .leading, spacing: 8) {
                        Text(title)
                            .nfFont(.title)
                            .foregroundStyle(.ink)
                            .multilineTextAlignment(centered ? .center : .leading)
                            .accessibilityAddTraits(.isHeader)
                        Text(description)
                            .nfFont(.body)
                            .foregroundStyle(.inkMuted)
                            .multilineTextAlignment(centered ? .center : .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .arrive(1)
                }
                .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                content
                    .arrive(2)
                footer
                    .nfFont(.label)
                    .foregroundStyle(.inkMuted)
                    .arrive(3)
            }
            .padding(.horizontal, Space.page)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .themedBackground()
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension AuthScreen where Header == EmptyView {
    init(title: String, description: String, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(title: title, description: description, header: { EmptyView() }, content: content, footer: footer)
    }
}

/// A symbol in a soft circle over a centered title: the reset and code screens.
struct AuthSymbol: View {
    let systemName: String
    var flow: Flow = .recover
    /// Changing it bounces the symbol, as when an email has gone.
    var bounce: Bool = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 28, weight: .semibold))
            .foregroundStyle(flow.text)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.bounce, value: bounce)
            .frame(width: 72, height: 72)
            .background(flow.subtle, in: .circle)
            .accessibilityHidden(true)
    }
}

/// Log in's greeting: the remembered account's initial in a ring that settles as it appears,
/// or the logo when no account is remembered.
struct ReturningBadge: View {
    let name: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var settled = false

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.border, lineWidth: 1)
                .frame(width: 96, height: 96)
                .scaleEffect(settled || reduceMotion ? 1 : 0.7)
                .opacity(settled || reduceMotion ? 1 : 0)
            if let initial = name?.trimmingCharacters(in: .whitespaces).first {
                Text(String(initial).uppercased())
                    .nfFont(.display)
                    .frame(width: 76, height: 76)
                    .accentFill(.circle, isOn: true)
            } else {
                LogoMark()
                    .scaleEffect(1.6)
                    .frame(width: 76, height: 76)
            }
        }
        .accessibilityHidden(true)
        .onAppear { withAnimation(.nfExpand.delay(0.1)) { settled = true } }
    }
}

/// Sign up's header: the three steps to a set-up app, the first lit.
struct SignUpSteps: View {
    private let steps = ["Account", "About you", "Your plan"]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(spacing: 6) {
                    Text("\(index + 1)")
                        .nfFont(.caption)
                        .frame(width: 20, height: 20)
                        .accentFill(.circle, isOn: index == 0)
                        .overlay(Circle().strokeBorder(index == 0 ? Color.clear : Color.border))
                        .foregroundStyle(index == 0 ? AnyShapeStyle(.onInk) : AnyShapeStyle(.inkMuted))
                    Text(step)
                        .nfFont(.caption)
                        .foregroundStyle(index == 0 ? .ink : .inkMuted)
                        .lineLimit(1)
                }
                if index < steps.count - 1 {
                    Capsule().fill(Color.border).frame(height: 1).frame(maxWidth: 24)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step 1 of 3: your account. Then about you, and your plan.")
    }
}
