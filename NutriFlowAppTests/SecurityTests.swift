import Foundation
import Testing
@testable import NutriFlowApp

struct GoogleSignInTests {
    let google = GoogleSignIn(clientID: "123-abc.apps.googleusercontent.com")

    @Test func callsBackOnTheReversedClientID() {
        #expect(google.callbackScheme == "com.googleusercontent.apps.123-abc")
        #expect(google.redirectURI == "com.googleusercontent.apps.123-abc:/oauth2redirect")
    }

    @Test func asksForACodeWithAOneTimeChallenge() throws {
        let attempt = google.start()
        let items = try #require(URLComponents(url: attempt.url, resolvingAgainstBaseURL: false)?.queryItems)
        let value = { (name: String) in items.first { $0.name == name }?.value }
        #expect(value("response_type") == "code")
        #expect(value("code_challenge_method") == "S256")
        #expect(value("state") == attempt.state)
        // The challenge is derived from the verifier, which never leaves the phone until the trade.
        #expect(value("code_challenge") != attempt.verifier)
        #expect(google.start().state != attempt.state)
    }

    @Test func takesOnlyTheCodeMeantForThisAttempt() throws {
        let attempt = google.start()
        let good = URL(string: "\(google.redirectURI)?state=\(attempt.state)&code=4/abc")!
        #expect(try google.code(from: good, for: attempt) == "4/abc")
        let otherState = URL(string: "\(google.redirectURI)?state=forged&code=4/abc")!
        #expect(throws: GoogleSignIn.Failure.mismatched) { try google.code(from: otherState, for: attempt) }
        let refused = URL(string: "\(google.redirectURI)?error=access_denied&state=\(attempt.state)")!
        #expect(throws: GoogleSignIn.Failure.refused("access_denied")) { try google.code(from: refused, for: attempt) }
    }
}

struct AccountSecurityTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "AccountSecurityTests.\(UUID().uuidString)")!

    @Test func changingThePasswordKeepsThisPhoneSignedInWithTheNewToken() async throws {
        let loggedIn = Data(#"{"user":\#(userJSON),"token":"old"}"#.utf8)
        let server = StubServer { request in
            request.url?.path == "/api/auth/login"
                ? (200, loggedIn)
                : (200, Data(#"{"message":"Password updated. Other devices were signed out.","token":"new"}"#.utf8))
        }
        let store = SessionStore(api: server.client, vault: vault, defaults: defaults)
        defer { vault.delete() }
        try await store.logIn(email: "sam@example.com", password: "secret12")

        try await store.changePassword(current: "secret12", new: "secret123")

        #expect(store.session?.token == "new")
        let saved = try JSONDecoder().decode(Session.self, from: try #require(vault.read()))
        #expect(saved.token == "new")
        #expect(server.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer old")
    }

    @Test func olderSavedAccountsAreNotNaggedAboutTheirEmail() throws {
        let user = try JSONDecoder().decode(User.self, from: Data(userJSON.utf8))
        #expect(user.emailVerified)
        #expect(user.hasPassword)
        #expect(!user.google)
        let google = try JSONDecoder().decode(User.self, from: Data(userJSON.replacingOccurrences(
            of: #""_id":"#, with: #""emailVerified":false,"hasPassword":false,"google":true,"_id":"#).utf8))
        #expect(!google.emailVerified)
        #expect(!google.hasPassword)
        #expect(google.google)
    }

    @Test func theLockStartsLockedOnlyWhenItIsOn() async {
        #expect(!AppLock(defaults: defaults).isLocked)
        defaults.set(true, forKey: AppLock.enabledKey)
        let lock = AppLock(defaults: defaults)
        #expect(lock.isLocked)
        // Turning it off needs no Face ID, and opens it.
        #expect(await lock.setEnabled(false))
        #expect(!lock.isLocked)
        #expect(!lock.isEnabled)
    }
}

struct GoogleSignUpTests {
    let vault = KeychainItem(service: "perezdev.NutriFlowApp.tests.\(UUID().uuidString)")
    let defaults = UserDefaults(suiteName: "GoogleSignUpTests.\(UUID().uuidString)")!

    @Test func anUnknownGoogleAccountIsNotSignedInButOfferedSignUp() async throws {
        let server = StubServer(status: 200, json: #"{"needsSignUp":true,"signUp":{"token":"s1","email":"new@example.com","name":"Nova"}}"#)
        let store = SessionStore(api: server.client, vault: vault, defaults: defaults)
        defer { vault.delete() }

        let offer = try await store.signInWithGoogle(idToken: "google-id-token")

        #expect(offer == GoogleSignUpOffer(token: "s1", email: "new@example.com", name: "Nova"))
        #expect(store.user == nil)
        #expect(vault.read() == nil)
    }

    @Test func aKnownGoogleAccountSignsIn() async throws {
        let server = StubServer(status: 200, json: #"{"user":\#(userJSON),"token":"t0k"}"#)
        let store = SessionStore(api: server.client, vault: vault, defaults: defaults)
        defer { vault.delete() }

        #expect(try await store.signInWithGoogle(idToken: "google-id-token") == nil)
        #expect(store.user?.username == "Sam")
    }

    @Test func finishingSignUpSendsTheChosenNameWithTheOffer() async throws {
        let server = StubServer(status: 201, json: #"{"result":\#(userJSON),"token":"t0k"}"#)
        let store = SessionStore(api: server.client, vault: vault, defaults: defaults)
        defer { vault.delete() }

        try await store.signUpWithGoogle(GoogleSignUpOffer(token: "s1", email: "sam@example.com", name: "Sam"), name: "  Sammy ")

        #expect(store.user?.username == "Sam")
        #expect(try server.lastBody() == ["signUpToken": "s1", "username": "Sammy"])
        #expect(server.lastRequest?.url?.path == "/api/auth/google/register")
    }
}
