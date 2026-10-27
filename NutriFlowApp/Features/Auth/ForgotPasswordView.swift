import SwiftUI

/// Emails a reset link. The link opens the website, where the new password is chosen.
struct ForgotPasswordView: View {
    @Environment(SessionStore.self) private var store
    @State var email: String
    let onDone: () -> Void

    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var confirmation: String?
    @FocusState private var emailFocused: Bool

    var body: some View {
        AuthScreen(title: "Reset your password", description: "We’ll email you a link to choose a new one.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                if let confirmation {
                    Label(confirmation, systemImage: "envelope")
                        .font(.nfBody)
                        .foregroundStyle(.ink)
                        .panel()
                        .transition(.nfArrive)
                    Button("Back to log in", action: onDone)
                        .buttonStyle(InkButtonStyle())
                } else {
                    FormField(label: "Email", isFocused: emailFocused) {
                        TextField("Email", text: $email, prompt: .placeholder("you@example.com"))
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.send)
                            .focused($emailFocused)
                            .onSubmit(send)
                            .accessibilityIdentifier("email")
                    }

                    Button(action: send) {
                        if isLoading { ProgressView().tint(.onInk) } else { Text("Send reset link") }
                    }
                    .buttonStyle(InkButtonStyle())
                    .disabled(!email.contains("@") || isLoading)
                }
            }
            .errorFeedback(errorMessage)
            .animation(.nfBase, value: confirmation)
        } footer: {
            if confirmation == nil {
                Button("Back to log in", action: onDone)
                    .foregroundStyle(.ink)
                    .underline()
            }
        }
        .onAppear { emailFocused = email.isEmpty }
    }

    private func send() {
        guard email.contains("@"), !isLoading else { return }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                confirmation = try await store.requestPasswordReset(email: email)
                emailFocused = false
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isLoading = false
        }
    }
}
