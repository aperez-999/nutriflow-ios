import SwiftUI

/// After Continue with Google for an email NutriFlow doesn't know: the account is made only
/// here, once the user has seen it and chosen their name. It's linked to Google, so there's
/// no password to pick.
struct GoogleSignUpView: View {
    @Environment(SessionStore.self) private var store
    let offer: GoogleSignUpOffer
    /// Switches to log in with this email, when it already has an account.
    let onLogIn: (String) -> Void

    @State private var name = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var nameError: String?
    @State private var emailTaken = false
    @FocusState private var nameFocused: Bool

    private var canSubmit: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && !isLoading }

    var body: some View {
        AuthScreen(title: "Finish creating your account",
                   description: "There’s no NutriFlow account for this Google account yet. Choose your name and it’s ready.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if emailTaken {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("That email already has an account.")
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                        Button("Log in instead") { onLogIn(offer.email) }
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .underline()
                    }
                    .panel(padding: 16)
                }

                HStack(spacing: 12) {
                    Image("GoogleG")
                        .resizable()
                        .frame(width: 20, height: 20)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Signing up with Google as")
                            .nfFont(.caption)
                            .foregroundStyle(.inkMuted)
                        Text(offer.email)
                            .nfFont(.label)
                            .foregroundStyle(.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .accessibilityIdentifier("googleEmail")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .panel(padding: 16)
                .accessibilityElement(children: .combine)

                FormField(label: "Name", error: nameError, isFocused: nameFocused) {
                    TextField("Name", text: $name, prompt: .placeholder("What should the coach call you?"))
                        .textContentType(.nickname)
                        .submitLabel(.go)
                        .focused($nameFocused)
                        .onSubmit(signUp)
                        .onChange(of: name) { nameError = nil }
                        .accessibilityIdentifier("name")
                }

                Button(action: signUp) {
                    if isLoading { ProgressView().tint(.onInk) } else { Text("Create account") }
                }
                .buttonStyle(InkButtonStyle())
                .disabled(!canSubmit)
                .padding(.top, 4)
                .accessibilityIdentifier("finishGoogleSignUp")

                LegalNote()
            }
            .errorFeedback(errorMessage)
        } footer: {
            Text("Nothing is saved until you tap Create account.")
        }
        .onAppear {
            if name.isEmpty { name = offer.name }
            nameFocused = true
        }
    }

    private func signUp() {
        guard canSubmit else { return }
        isLoading = true
        errorMessage = nil
        nameError = nil
        emailTaken = false
        Task {
            do {
                try await store.signUpWithGoogle(offer, name: name)
            } catch {
                let message = (error as? APIError)?.message ?? APIError.genericMessage
                if message.localizedCaseInsensitiveContains("name is taken") {
                    nameError = message
                    nameFocused = true
                } else if message.localizedCaseInsensitiveContains("already exists") {
                    emailTaken = true
                } else {
                    errorMessage = message
                }
                isLoading = false
            }
        }
    }
}
