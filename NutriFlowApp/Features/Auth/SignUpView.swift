import SwiftUI

struct SignUpView: View {
    @Environment(SessionStore.self) private var store
    /// Switches to log in with this email, when it already has an account.
    let onLogIn: (String) -> Void
    /// Continue with Google found no account: finish signing up.
    let onGoogleSignUp: (GoogleSignUpOffer) -> Void

    static let minimumPasswordLength = 8

    private enum Field { case name, email, password, confirm }

    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var emailTaken = false
    @State private var nameError: String?
    @FocusState private var focus: Field?

    private var passwordsMismatch: Bool {
        !confirmation.isEmpty && confirmation != password
    }

    private var canSubmit: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && email.contains("@")
            && password.count >= Self.minimumPasswordLength
            && confirmation == password
            && !isLoading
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

                FormField(label: "Email", isFocused: focus == .email) {
                    TextField("Email", text: $email, prompt: .placeholder("you@example.com"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focus, equals: .email)
                        .onSubmit { focus = .password }
                        .onChange(of: email) { emailTaken = false }
                        .accessibilityIdentifier("email")
                }

                FormField(label: "Password", hint: "At least \(Self.minimumPasswordLength) characters.", isFocused: focus == .password) {
                    PasswordInput(placeholder: "Choose a password", text: $password, contentType: .newPassword)
                        .submitLabel(.next)
                        .focused($focus, equals: .password)
                        .onSubmit { focus = .confirm }
                        .accessibilityIdentifier("password")
                }

                FormField(
                    label: "Confirm password",
                    error: passwordsMismatch ? "The passwords don’t match." : nil,
                    isFocused: focus == .confirm
                ) {
                    PasswordInput(placeholder: "Type it again", text: $confirmation, contentType: .newPassword)
                        .submitLabel(.go)
                        .focused($focus, equals: .confirm)
                        .onSubmit(signUp)
                        .accessibilityIdentifier("confirmPassword")
                }

                Button(action: signUp) {
                    if isLoading { ProgressView().tint(.onInk) } else { Text("Create account") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(!canSubmit)
                .padding(.top, 4)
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
                } else {
                    errorMessage = message
                }
                isLoading = false
            }
        }
    }
}
