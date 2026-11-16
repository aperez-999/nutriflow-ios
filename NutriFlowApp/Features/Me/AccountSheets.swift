import SwiftUI

/// Name and email.
struct ProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onSave: (String, String) async throws -> Void

    @State private var name: String
    @State private var email: String
    @State private var isSaving = false
    @State private var errorMessage: String?

    init(user: User, onSave: @escaping (String, String) async throws -> Void) {
        _name = State(initialValue: user.username)
        _email = State(initialValue: user.email)
        self.onSave = onSave
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && email.contains("@") && !isSaving
    }

    var body: some View {
        SheetScaffold(title: "Name and email", detail: "Your coach calls you by this name. You log in with the email.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                FormField(label: "Name") {
                    TextField("Name", text: $name, prompt: .placeholder("Your name"))
                        .textContentType(.nickname)
                        .accessibilityIdentifier("profileName")
                }
                FormField(label: "Email") {
                    TextField("Email", text: $email, prompt: .placeholder("you@example.com"))
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("profileEmail")
                }
            }
            .errorFeedback(errorMessage)
        } action: {
            Button { save { try await onSave(name, email) } } label: {
                if isSaving { ProgressView().tint(.onInk) } else { Text("Save") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("saveProfile")
        }
        .presentationDetents([.medium, .large])
    }

    private func save(_ work: @escaping () async throws -> Void) {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await work()
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// A new password, after the current one.
struct PasswordSheet: View {
    @Environment(\.dismiss) private var dismiss
    /// A Google account adds its first password without a current one.
    var hasPassword = true
    let onSave: (String, String) async throws -> Void

    private enum Field { case current, new, confirmation }

    @State private var current = ""
    @State private var new = ""
    @State private var confirmation = ""
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focus: Field?

    private var mismatch: Bool { !confirmation.isEmpty && confirmation != new }
    private var canSave: Bool {
        (!current.isEmpty || !hasPassword) && new.count >= SignUpView.minimumPasswordLength && confirmation == new && !isSaving
    }

    var body: some View {
        SheetScaffold(title: hasPassword ? "Change password" : "Add a password",
                      detail: hasPassword ? "Other devices are signed out. You stay logged in on this phone."
                                          : "You sign in with Google. A password lets you log in with your email too.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                if hasPassword {
                    FormField(label: "Current password") {
                        PasswordInput(placeholder: "Your current password", text: $current)
                            .focused($focus, equals: .current)
                            .submitLabel(.next)
                            .onSubmit { focus = .new }
                            .accessibilityIdentifier("currentPassword")
                    }
                }
                FormField(label: "New password", hint: "At least \(SignUpView.minimumPasswordLength) characters.") {
                    PasswordInput(placeholder: "Choose a new one", text: $new, contentType: .newPassword)
                        .focused($focus, equals: .new)
                        .submitLabel(.next)
                        .onSubmit { focus = .confirmation }
                        .accessibilityIdentifier("newPassword")
                }
                FormField(label: "Confirm new password", error: mismatch ? "The passwords don’t match." : nil) {
                    PasswordInput(placeholder: "Type it again", text: $confirmation, contentType: .newPassword)
                        .focused($focus, equals: .confirmation)
                        .submitLabel(.done)
                        .onSubmit { if canSave { save() } }
                        .accessibilityIdentifier("confirmNewPassword")
                }
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(action: save) {
                if isSaving { ProgressView().tint(.onInk) } else { Text(hasPassword ? "Change password" : "Add password") }
            }
            .buttonStyle(InkButtonStyle())
            .disabled(!canSave)
            .accessibilityIdentifier("savePassword")
        }
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await onSave(current, new)
                dismiss()
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isSaving = false
            }
        }
    }
}

/// Deleting the account, with what it means, behind the password (or, for an account without
/// one, its email typed out).
struct DeleteAccountSheet: View {
    var hasPassword = true
    let onDelete: (String) async throws -> Void

    @State private var password = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    var body: some View {
        SheetScaffold(title: "Delete account", detail: "This can’t be undone.") {
            VStack(alignment: .leading, spacing: 18) {
                if let errorMessage { ErrorNote(message: errorMessage) }
                Text("Your account and everything in it go: meals, workouts, check-ins, plans and conversations, on the website too. Download your data first if you want a copy.")
                    .nfFont(.body)
                    .foregroundStyle(.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if hasPassword {
                    FormField(label: "Password") {
                        PasswordInput(placeholder: "Your password", text: $password)
                            .accessibilityIdentifier("deletePassword")
                    }
                } else {
                    FormField(label: "Your account’s email") {
                        TextField("Email", text: $password, prompt: .placeholder("you@example.com"))
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("deletePassword")
                    }
                }
            }
            .errorFeedback(errorMessage)
        } action: {
            Button(role: .destructive, action: delete) {
                Group {
                    if isDeleting { ProgressView().tint(.white) } else { Text("Delete my account") }
                }
                .nfFont(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Color.danger, in: .rect(cornerRadius: Radius.control))
            }
            .buttonStyle(PressableStyle())
            .disabled(password.isEmpty || isDeleting)
            .opacity(password.isEmpty ? 0.35 : 1)
            .accessibilityIdentifier("confirmDelete")
        }
        .presentationDetents([.medium, .large])
    }

    private func delete() {
        isDeleting = true
        errorMessage = nil
        Task {
            do {
                // On success the session ends and the app returns to the welcome screen.
                try await onDelete(password)
            } catch {
                errorMessage = (error as? APIError)?.message ?? APIError.genericMessage
                isDeleting = false
            }
        }
    }
}
