import SwiftUI

/// Two-step sign-in: after the password, a code by email. Turning it on sends a code first, so
/// it only goes on once the inbox is known to get them; turning it off needs the password.
struct TwoStepSheet: View {
    @Environment(SessionStore.self) private var session
    @Environment(\.dismiss) private var dismiss
    let user: User

    @State private var codeSent = false
    @State private var code = ""
    @State private var password = ""
    @State private var isWorking = false
    @State private var errorMessage: String?

    var body: some View {
        SheetScaffold(title: "Two-step sign-in",
                      detail: user.twoFactor ? "On. Signing in with your password also needs a code from your email." : "After your password, a code we email you. Someone with only your password can’t get in.") {
            VStack(alignment: .leading, spacing: 20) {
                if let errorMessage {
                    ErrorNote(message: errorMessage)
                }
                if user.twoFactor {
                    if user.hasPassword {
                        FormField(label: "Password") {
                            PasswordInput(placeholder: "Your password", text: $password)
                                .accessibilityIdentifier("twoStepPassword")
                        }
                    }
                } else if !user.emailVerified {
                    Text("Confirm your email first, so the codes reach you.")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                } else if codeSent {
                    Text("We sent a code to \(user.email).")
                        .nfFont(.body)
                        .foregroundStyle(.inkMuted)
                    FormField(label: "Code") {
                        TextField("Code", text: $code, prompt: .placeholder("123456"))
                            .textContentType(.oneTimeCode)
                            .keyboardType(.numberPad)
                            .nfFont(.title)
                            .tracking(6)
                            .accessibilityIdentifier("twoStepCode")
                    }
                    .transition(.nfArrive)
                }
            }
            .animation(.nfBase, value: codeSent)
            .errorFeedback(errorMessage)
            .onChange(of: code) { _, new in
                let digits = String(new.filter(\.isNumber).prefix(6))
                if digits != new { code = digits }
            }
        } action: {
            Button(action: act) {
                if isWorking { ProgressView().tint(.onInk) } else { Text(actionTitle) }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(!canAct)
            .accessibilityIdentifier("twoStepAction")
        }
    }

    private var actionTitle: String {
        if user.twoFactor { return "Turn off" }
        return codeSent ? "Turn on" : "Send a code"
    }

    private var canAct: Bool {
        guard !isWorking else { return false }
        if user.twoFactor { return !user.hasPassword || !password.isEmpty }
        if !user.emailVerified { return false }
        return !codeSent || code.count == 6
    }

    private func act() {
        isWorking = true
        errorMessage = nil
        Task {
            do {
                if user.twoFactor {
                    try await session.disableTwoFactor(password: password)
                    dismiss()
                } else if codeSent {
                    try await session.enableTwoFactor(code: code)
                    dismiss()
                } else {
                    try await session.startTwoFactor()
                    codeSent = true
                }
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
            }
            isWorking = false
        }
    }
}
