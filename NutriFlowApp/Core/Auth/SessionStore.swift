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

    /// Signs in; returns the challenge when the account wants an emailed code too.
    @discardableResult
    func logIn(email: String, password: String) async throws -> LogInChallenge? {
        switch try await api.logIn(email: normalized(email), password: password) {
        case .signedIn(let response):
            start(response)
            return nil
        case .needsCode(let challenge):
            return challenge
        }
    }

    func finishLogIn(code: String, challenge: LogInChallenge) async throws {
        start(try await api.verifyLogInCode(code, challenge: challenge))
    }

    func resendLogInCode(_ challenge: LogInChallenge) async throws -> String {
        try await api.resendLogInCode(challenge)
    }

    func startTwoFactor() async throws {
        try await authorized { try await $0.startTwoFactor(token: $1) }
    }

    func enableTwoFactor(code: String) async throws {
        update(try await authorized { try await $0.enableTwoFactor(code: code, token: $1) })
    }

    func disableTwoFactor(password: String) async throws {
        update(try await authorized { try await $0.disableTwoFactor(password: password, token: $1) })
    }

    func signUp(name: String, email: String, password: String) async throws {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        start(try await api.register(name: name, email: normalized(email), password: password))
    }

    /// Signs in with Google; returns the offer to finish signing up when there's no account yet.
    func signInWithGoogle(idToken: String) async throws -> GoogleSignUpOffer? {
        switch try await api.signInWithGoogle(idToken: idToken) {
        case .signedIn(let response):
            start(response)
            return nil
        case .needsSignUp(let offer):
            return offer
        }
    }

    func signUpWithGoogle(_ offer: GoogleSignUpOffer, name: String) async throws {
        start(try await api.registerWithGoogle(offer, name: name.trimmingCharacters(in: .whitespacesAndNewlines)))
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

    /// Picks up changes made elsewhere (goals edited on the website). Failing quietly is fine:
    /// the saved account stays until the next try.
    func refreshUser() async {
        guard let user = try? await authorized({ try await $0.me(token: $1) }) else { return }
        update(user)
    }

    func updateCoachStyle(_ style: CoachStyle) async throws {
        update(try await authorized { try await $0.updateCoachStyle(style, token: $1) })
    }

    func updateAbout(_ about: User.About) async throws {
        update(try await authorized { try await $0.updateAbout(about, token: $1) })
    }

    func updateMeals(_ meals: [String]) async throws {
        update(try await authorized { try await $0.updateMeals(meals, token: $1) })
    }

    func updateFavoriteFoods(_ names: [String]) async throws {
        update(try await authorized { try await $0.updateFavoriteFoods(names, token: $1) })
    }

    func updateSavedMeals(_ savedMeals: [SavedMeal]) async throws {
        update(try await authorized { try await $0.updateSavedMeals(savedMeals, token: $1) })
    }

    func updateBody(_ body: User.Body) async throws {
        update(try await authorized { try await $0.updateBody(body, token: $1) })
    }

    func uploadAvatar(_ jpeg: Data) async throws {
        update(try await authorized { try await $0.uploadAvatar(jpeg, token: $1) })
    }

    func deleteAvatar() async throws {
        update(try await authorized { try await $0.deleteAvatar(token: $1) })
    }

    func updateProfile(name: String, email: String) async throws {
        let user = try await authorized {
            try await $0.updateProfile(name: name.trimmingCharacters(in: .whitespaces), email: normalized(email), token: $1)
        }
        update(user)
        let account = RememberedAccount(name: user.username, email: user.email)
        account.save(to: defaults)
        remembered = account
    }

    /// Other devices are signed out; this one carries on with the new token.
    func changePassword(current: String, new: String) async throws {
        replaceToken(try await authorized { try await $0.changePassword(current: current, new: new, token: $1) })
        if var user, !user.hasPassword {
            user.hasPassword = true
            update(user)
        }
    }

    func signOutOtherDevices() async throws {
        replaceToken(try await authorized { try await $0.signOutOtherDevices(token: $1) })
    }

    func resendVerification() async throws -> String {
        try await authorized { try await $0.resendVerification(token: $1) }
    }

    private func replaceToken(_ token: String) {
        guard let session else { return }
        let renewed = Session(token: token, user: session.user)
        try? vault.write(JSONEncoder().encode(renewed))
        self.session = renewed
    }

    func exportData() async throws -> Data {
        try await authorized { try await $0.exportData(token: $1) }
    }

    /// Deletes the account on the server, then everything about it on this phone.
    func deleteAccount(password: String) async throws {
        try await authorized { try await $0.deleteAccount(password: password, token: $1) }
        forgetRememberedAccount()
        signOut()
    }

    func signOut() {
        if let id = session?.user.id { DiskCache.unsent(id).clear() }
        // A workout or page in progress isn't the next account's.
        SessionDraft.clear(defaults)
        NotebookSheet.keep("", defaults: defaults)
        RestClock.shared.stop()
        clearAccountData()
        sessionEnded = false
    }

    private static let endedMessage = "Your session ended. Log in again to continue."

    /// The session ran out. What's waiting to be sent stays for the next log in.
    private func endSession() {
        clearAccountData()
        sessionEnded = true
    }

    /// The session and this phone's cached copy of the account's data.
    private func clearAccountData() {
        if let id = session?.user.id { DiskCache.forAccount(id).clear() }
        // Reminders are about this account's logs, so they go with it.
        Task { await Reminders.clear() }
        vault.delete()
        session = nil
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
