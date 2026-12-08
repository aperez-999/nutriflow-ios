import SwiftUI

struct SignUpView: View {
    @Environment(SessionStore.self) private var store
    /// Switches to log in with this email, when it already has an account.
    let onLogIn: (String) -> Void
    /// Continue with Google found no account: finish signing up.
    let onGoogleSignUp: (GoogleSignUpOffer) -> Void

    static let minimumPasswordLength = 10

    private enum Field { case name, email, password }

    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var emailTaken = false
    @State private var nameError: String?
    /// The server's reason a password won't do ("too easy to guess"), shown under it.
    @State private var passwordError: String?
    /// Shown once the field is left, not while still typing.
    @State private var emailTouched = false
    @FocusState private var focus: Field?

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && EmailCheck.isValid(email)
            && password.count >= Self.minimumPasswordLength
            && !isLoading
    }

    /// "4 more characters", counting down, then a plain note.
    static func passwordHint(_ password: String) -> String {
        let missing = minimumPasswordLength - password.count
        if password.isEmpty { return "At least \(minimumPasswordLength) characters. A few words together is easy to remember." }
        return missing > 0 ? "\(missing) more character\(missing == 1 ? "" : "s")" : "Long enough"
    }

    var body: some View {
        AuthScreen(title: "Create your account", description: "Takes a minute. Your first check-in comes right after.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if emailTaken {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("That email already has an account.")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        Button("Log in instead") { onLogIn(email) }
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .underline()
                    }
                    .panel(padding: 16)
                    .transition(.nfArrive)
                }

                GoogleSignInButton(onNeedsSignUp: onGoogleSignUp) { errorMessage = $0 }

                FormField(label: "Name", error: nameError, isFocused: focus == .name) {
                    TextField("Name", text: $name, prompt: .placeholder("What should the coach call you?"))
                        .textContentType(.nickname)
                        .submitLabel(.next)
                        .focused($focus, equals: .name)
                        .onSubmit { focus = .email }
                        .onChange(of: name) { nameError = nil }
                        .accessibilityIdentifier("name")
                }

                FormField(label: "Email", error: emailTouched ? EmailCheck.problem(email) : nil, isFocused: focus == .email) {
                    TextField("Email", text: $email, prompt: .placeholder("you@example.com"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                        .onChange(of: email) { emailTaken = false }
                        .onChange(of: focus) { old, _ in if old == .email { emailTouched = true } }
                        .accessibilityIdentifier("email")
                }

                FormField(label: "Password", hint: Self.passwordHint(password), error: passwordError, isFocused: focus == .password) {
                    PasswordInput(placeholder: "Choose a password", text: $password, contentType: .newPassword)
                        .submitLabel(.go)
                        .focused($focus, equals: .password)
                        .onSubmit(signUp)
                        .onChange(of: password) { passwordError = nil }
                        .accessibilityIdentifier("password")
                }

                Button(action: signUp) {
                    if isLoading { ProgressView().tint(.onInk) } else { Text("Create account") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(!canSubmit)
                .padding(.top, 4)

                LegalNote()
            }
            .errorFeedback(errorMessage)
            .animation(.nfBase, value: emailTaken)
        } footer: {
            HStack(spacing: 4) {
                Text("Already have an account?")
                Button("Log in") { onLogIn(email) }
                    .foregroundStyle(.ink)
                    .underline()
            }
        }
        .onAppear { focus = .name }
    }

    private func signUp() {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        emailTaken = false
        nameError = nil
        passwordError = nil
        Task {
            do {
                try await store.signUp(name: name, email: email, password: password)
            } catch {
                let message = (error as? APIError)?.message ?? APIError.genericMessage
                if message.localizedCaseInsensitiveContains("already exists") {
                    emailTaken = true
                } else if message.localizedCaseInsensitiveContains("name is taken") {
                    nameError = message
                    focus = .name
                } else if message.localizedCaseInsensitiveContains("password") {
                    passwordError = message
                    focus = .password
                } else {
                    errorMessage = message
                }
                isLoading = false
            }
        }
    }
}

/// "By creating an account you agree to the Terms and the Privacy Policy", with both linked.
struct LegalNote: View {
    var body: some View {
        let terms = AppConfig.productionURL.appending(path: "terms")
        let privacy = AppConfig.productionURL.appending(path: "privacy")
        let markdown = "By creating an account, you agree to the [Terms](\(terms.absoluteString)) and the [Privacy Policy](\(privacy.absoluteString))."
        Text((try? AttributedString(markdown: markdown)) ?? AttributedString(markdown))
            .nfFont(.caption)
            .foregroundStyle(.inkMuted)
            .tint(.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("legalNote")
    }
}
