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
    @FocusState private var focus: Field?

    private var canSubmit: Bool {
        !email.trimmingCharacters(in: .whitespaces).isEmpty && !password.isEmpty && !isLoading
    }

    var body: some View {
        AuthScreen(title: title, description: description) {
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
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()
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
                    .font(.nfLabel)
                    .foregroundStyle(.ink)
                    .underline()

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
                    .foregroundStyle(.ink)
                    .underline()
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
            : "Today’s verdict is waiting. Log in to see it."
    }

    private func logIn() {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                try await store.logIn(email: email, password: password)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isLoading = false
            }
        }
    }
}
