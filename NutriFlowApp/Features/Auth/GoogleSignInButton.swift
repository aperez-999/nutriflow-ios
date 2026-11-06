import AuthenticationServices
import SwiftUI

/// "Continue with Google" above the email form, with "or with email" under it. Shown only when
/// the app has a Google client ID (see `AppConfig.googleClientID`).
struct GoogleSignInButton: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    /// A Google account with no NutriFlow account yet: the user finishes signing up first.
    let onNeedsSignUp: (GoogleSignUpOffer) -> Void
    /// Errors show in the screen's own error note.
    let onError: (String?) -> Void

    @State private var isWorking = false

    var body: some View {
        if let clientID = AppConfig.googleClientID {
            VStack(spacing: 18) {
                Button { signIn(GoogleSignIn(clientID: clientID)) } label: {
                    HStack(spacing: 10) {
                        if isWorking {
                            ProgressView().tint(.ink)
                        } else {
                            Image("GoogleG")
                                .resizable()
                                .frame(width: 18, height: 18)
                                .accessibilityHidden(true)
                        }
                        Text("Continue with Google")
                    }
                }
                .buttonStyle(OutlineButtonStyle())
                .disabled(isWorking)
                .accessibilityIdentifier("continueWithGoogle")

                HStack(spacing: 12) {
                    Rectangle().fill(Color.border).frame(height: 1)
                    Text("or with email")
                        .font(.nfCaption)
                        .foregroundStyle(.inkMuted)
                        .fixedSize()
                    Rectangle().fill(Color.border).frame(height: 1)
                }
                .accessibilityHidden(true)
            }
        }
    }

    private func signIn(_ google: GoogleSignIn) {
        isWorking = true
        onError(nil)
        let attempt = google.start()
        Task {
            defer { isWorking = false }
            do {
                let callback = try await webAuthenticationSession.authenticate(
                    using: attempt.url, callbackURLScheme: google.callbackScheme, preferredBrowserSession: .shared)
                let code = try google.code(from: callback, for: attempt)
                let idToken = try await google.idToken(code: code, attempt: attempt)
                if let offer = try await store.signInWithGoogle(idToken: idToken) { onNeedsSignUp(offer) }
            } catch ASWebAuthenticationSessionError.canceledLogin {
                // The user closed the sheet; no error to show.
            } catch let error as APIError {
                onError(error.message)
            } catch {
                onError("Google sign-in didn’t go through. Try again.")
            }
        }
    }
}
