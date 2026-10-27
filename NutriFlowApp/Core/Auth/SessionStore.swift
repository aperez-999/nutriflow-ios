import Foundation
import Observation

/// Who is signed in. The session lives in the Keychain, so the app opens signed in until
/// the token expires (7 days) or the user signs out.
@Observable
final class SessionStore {
    private(set) var session: Session?
    /// True when the last session ended on its own, so log in can say why.
    private(set) var sessionEnded = false
    private(set) var remembered: RememberedAccount?

    /// For calls that don't need the account, such as search.
    let api: APIClient
    private let vault: KeychainItem
    private let defaults: UserDefaults

    init(api: APIClient = APIClient(), vault: KeychainItem = .session, defaults: UserDefaults = .standard, now: Date = .now) {
        self.api = api
        self.vault = vault
        self.defaults = defaults
        remembered = RememberedAccount.load(from: defaults)

        if let data = vault.read(), let saved = try? JSONDecoder().decode(Session.self, from: data) {
            if saved.isExpired(at: now) {
                vault.delete()
                sessionEnded = true
            } else {
                session = saved
            }
        }
    }

    var user: User? { session?.user }

    func logIn(email: String, password: String) async throws {
        start(try await api.logIn(email: normalized(email), password: password))
    }

    func signUp(name: String, email: String, password: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        start(try await api.register(name: name, email: normalized(email), password: password))
    }

    func requestPasswordReset(email: String) async throws -> String {
        try await api.requestPasswordReset(email: normalized(email))
    }

    /// Runs an API call with the session's token. A 401 means the session is over (expired or
    /// revoked): it ends here, and log in explains why.
    func authorized<Result>(_ call: (APIClient, String) async throws -> Result) async throws -> Result {
        guard let token = session?.token else { throw APIError.unauthorized(Self.endedMessage) }
        do {
            return try await call(api, token)
        } catch let error as APIError {
            if case .unauthorized = error { endSession() }
            throw error
        }
    }

    /// Keeps the signed-in user current after the server changed it (goals, profile).
    func update(_ user: User) {
        guard var session, session.user.id == user.id else { return }
        session.user = user
        try? vault.write(JSONEncoder().encode(session))
        self.session = session
    }

    func signOut() {
        vault.delete()
        session = nil
        sessionEnded = false
    }

    private static let endedMessage = "Your session ended. Log in again to continue."

    private func endSession() {
        vault.delete()
        session = nil
        sessionEnded = true
    }

    /// "Not you?": stop greeting the last account on this device.
    func forgetRememberedAccount() {
        RememberedAccount.forget(in: defaults)
        remembered = nil
    }

    /// Clears everything this store saves; the UI tests start from a fresh install this way.
    static func clearSavedState(vault: KeychainItem = .session, defaults: UserDefaults = .standard) {
        vault.delete()
        RememberedAccount.forget(in: defaults)
    }

    private func start(_ response: AuthResponse) {
        let session = Session(token: response.token, user: response.user)
        // If the Keychain refuses, the user stays signed in until the app closes.
        try? vault.write(JSONEncoder().encode(session))
        self.session = session
        sessionEnded = false

        let account = RememberedAccount(name: response.user.username, email: response.user.email)
        account.save(to: defaults)
        remembered = account
    }

    private func normalized(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
