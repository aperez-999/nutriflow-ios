import SwiftUI

struct LogInView: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.introPlaying) private var introPlaying
    let prefilledEmail: String?
    let onSignUp: () -> Void
    let onForgotPassword: (String) -> Void
    /// Continue with Google found no account: finish signing up.
    let onGoogleSignUp: (GoogleSignUpOffer) -> Void

    private enum Field { case email, password }

    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    /// Set when the password was right and an emailed code is the second step.
    @State private var challenge: LogInChallenge?
    @FocusState private var focus: Field?

    private var canSubmit: Bool {
        EmailCheck.isValid(email) && !password.isEmpty && !isLoading
    }

    var body: some View {
        if let challenge {
            LogInCodeView(challenge: challenge) {
                withAnimation(.nfBase) { self.challenge = nil }
                password = ""
                focus = .password
            }
            .transition(.nfArrive)
        } else {
            passwordStep
        }
    }

    private var passwordStep: some View {
        AuthScreen(title: title, description: description, centered: true) {
            ReturningBadge(name: store.remembered?.name)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                GoogleSignInButton(onNeedsSignUp: onGoogleSignUp) { errorMessage = $0 }

                if let remembered = store.remembered, email == remembered.email {
                    Button("Not you? Use another account") {
                        store.forgetRememberedAccount()
                        email = ""
                        focus = .email
                    }
                    .nfFont(.label)
                    .foregroundStyle(.tint)
                }

                FormField(label: "Email", isFocused: focus == .email) {
                    TextField("Email", text: $email, prompt: .placeholder("you@example.com"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                        .accessibilityIdentifier("email")
                }

                FormField(label: "Password", isFocused: focus == .password) {
                    PasswordInput(placeholder: "Your password", text: $password)
                        .submitLabel(.go)
                        .focused($focus, equals: .password)
                        .onSubmit(logIn)
                        .accessibilityIdentifier("password")
                }

                Button("Forgot password?") { onForgotPassword(email) }
                    .nfFont(.label)
                    .foregroundStyle(.tint)

                Button(action: logIn) {
                    if isLoading { ProgressView().tint(.onInk) } else { Text("Log in") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(!canSubmit)
                .padding(.top, 4)
            }
            .errorFeedback(errorMessage)
        } footer: {
            HStack(spacing: 4) {
                Text("New to NutriFlow?")
                Button("Create an account", action: onSignUp)
                    .foregroundStyle(.tint)
            }
        }
        .onAppear {
            if email.isEmpty {
                email = prefilledEmail ?? store.remembered?.email ?? ""
            }
            if !introPlaying { focusFirstField() }
        }
        .onChange(of: introPlaying) { _, playing in
            if !playing { focusFirstField() }
        }
    }

    private func focusFirstField() {
        focus = email.isEmpty ? .email : .password
    }

    private var title: String {
        store.remembered.map { "Welcome back, \($0.name)." } ?? "Welcome back."
    }

    private var description: String {
        store.sessionEnded
            ? "Your session ended. Log in again to pick up where you left off."
            : "Log in to see today."
    }

    private func logIn() {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                if let needed = try await store.logIn(email: email, password: password) {
                    withAnimation(.nfBase) { challenge = needed }
                    isLoading = false
                }
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isLoading = false
            }
        }
    }
}

/// The second step of a two-step sign-in: the 6-digit code from the email. iOS offers the code
/// from Mail above the keyboard, and a full code sends itself.
private struct LogInCodeView: View {
    @Environment(SessionStore.self) private var store
    let challenge: LogInChallenge
    let onBack: () -> Void

    @State private var code = ""
    @State private var isVerifying = false
    @State private var isResending = false
    @State private var errorMessage: String?
    @State private var notice: String?
    @FocusState private var focused: Bool

    var body: some View {
        AuthScreen(title: "Check your email.", description: "We sent a 6-digit code to \(challenge.email).", centered: true) {
            AuthSymbol(systemName: "envelope.badge", bounce: notice != nil)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if let notice {
                    Text(notice)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                }
                FormField(label: "Code", isFocused: focused) {
                    TextField("Code", text: $code, prompt: .placeholder("123456"))
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .nfFont(.title)
                        .tracking(6)
                        .focused($focused)
                        .accessibilityIdentifier("logInCode")
                }
                Button(action: verify) {
                    if isVerifying { ProgressView().tint(.onInk) } else { Text("Log in") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(code.count != 6 || isVerifying)
                .accessibilityIdentifier("verifyLogInCode")

                HStack {
                    Button("Send a new code", action: resend)
                        .disabled(isResending)
                    Spacer()
                    Button("Back", action: onBack)
                }
                .nfFont(.label)
                .foregroundStyle(.ink)
            }
            .errorFeedback(errorMessage)
        } footer: {
            EmptyView()
        }
        .onAppear { focused = true }
        .onChange(of: code) { _, new in
            let digits = String(new.filter(\.isNumber).prefix(6))
            if digits != new { code = digits }
            if digits.count == 6 { verify() }
        }
    }

    private func verify() {
        guard code.count == 6, !isVerifying else { return }
        isVerifying = true
        errorMessage = nil
        Task {
            do {
                try await store.finishLogIn(code: code, challenge: challenge)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                code = ""
                isVerifying = false
            }
        }
    }

    private func resend() {
        isResending = true
        errorMessage = nil
        Task {
            do {
                notice = try await store.resendLogInCode(challenge)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isResending = false
        }
    }
}
