import SwiftUI

/// Emails a reset link. The link opens the website, where the new password is chosen.
struct ForgotPasswordView: View {
    @Environment(SessionStore.self) private var store
    @State var email: String
    let onDone: () -> Void

    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var confirmation: String?
    /// Seconds until another link can be sent.
    @State private var wait = 0
    @Environment(\.openURL) private var openURL
    @FocusState private var emailFocused: Bool

    var body: some View {
        AuthScreen(title: confirmation == nil ? "Reset your password" : "Check your email",
                   description: confirmation == nil ? "We’ll email you a link to choose a new one." : "The link is on its way to \(email).",
                   centered: true) {
            AuthSymbol(systemName: confirmation == nil ? "key" : "envelope.open", bounce: confirmation != nil)
        } content: {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }

                if let confirmation {
                    Text(confirmation)
                        .nfFont(.caption)
                        .foregroundStyle(.inkMuted)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .transition(.nfArrive)
                    // Mail's own link; without Mail installed the button does nothing.
                    Button("Open Mail") { openURL(URL(string: "message://")!) }
                        .buttonStyle(InkButtonStyle())
                        .accessibilityIdentifier("openMail")
                    Button(wait > 0 ? "Send again in \(wait) s" : "Send again", action: send)
                        .buttonStyle(OutlineButtonStyle())
                        .disabled(wait > 0 || isLoading)
                        .contentTransition(.numericText(countsDown: true))
                        .accessibilityIdentifier("sendAgain")
                    Button("Back to log in", action: onDone)
                        .nfFont(.label)
                        .foregroundStyle(.tint)
                        .frame(maxWidth: .infinity, minHeight: 44)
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
                    .disabled(!EmailCheck.isValid(email) || isLoading)
                }
            }
            .errorFeedback(errorMessage)
            .animation(.nfBase, value: confirmation)
        } footer: {
            if confirmation == nil {
                Button("Back to log in", action: onDone)
                    .foregroundStyle(.tint)
            }
        }
        .onAppear { emailFocused = email.isEmpty }
    }

    /// 30 seconds before another link, counted down on the button.
    private func startWait() {
        wait = 30
        Task {
            while wait > 0 {
                try? await Task.sleep(for: .seconds(1))
                withAnimation(.nfFast) { wait -= 1 }
            }
        }
    }

    private func send() {
        guard EmailCheck.isValid(email), !isLoading, wait == 0 else { return }
        isLoading = true
        errorMessage = nil
        Task {
            do {
                confirmation = try await store.requestPasswordReset(email: email)
                emailFocused = false
                startWait()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isLoading = false
        }
    }
}
