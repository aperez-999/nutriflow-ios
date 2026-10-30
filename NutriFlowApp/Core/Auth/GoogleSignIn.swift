import CryptoKit
import Foundation

/// Sign in with Google without Google's SDK: the OAuth flow Google documents for iOS apps.
/// The system browser sheet opens Google's page with a one-time code challenge (PKCE); Google
/// sends a code back to the app's reversed client ID scheme; the app trades it for an ID token,
/// which the server checks and signs in with.
struct GoogleSignIn {
    let clientID: String

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc".
    var callbackScheme: String {
        clientID.split(separator: ".").reversed().joined(separator: ".")
    }

    var redirectURI: String { "\(callbackScheme):/oauth2redirect" }

    struct Attempt {
        let url: URL
        let verifier: String
        let state: String
    }

    enum Failure: Error, Equatable {
        case refused(String)
        case mismatched
        case noToken
    }

    /// Google's sign-in page, with a fresh verifier and state for this attempt.
    func start() -> Attempt {
        let verifier = Self.randomString()
        let state = Self.randomString()
        let challenge = Self.base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
        var components = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: "openid email profile"),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "prompt", value: "select_account"),
        ]
        return Attempt(url: components.url!, verifier: verifier, state: state)
    }

    /// The code Google sent back, after checking it answers this attempt.
    func code(from callback: URL, for attempt: Attempt) throws -> String {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let value = { (name: String) in items.first { $0.name == name }?.value }
        if let error = value("error") { throw Failure.refused(error) }
        guard value("state") == attempt.state, let code = value("code"), !code.isEmpty else { throw Failure.mismatched }
        return code
    }

    /// Trades the code for Google's ID token.
    func idToken(code: String, attempt: Attempt, session: URLSession = APIClient.urlSession) async throws -> String {
        var request = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        var form = URLComponents()
        form.queryItems = [
            URLQueryItem(name: "code", value: code),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "grant_type", value: "authorization_code"),
            URLQueryItem(name: "code_verifier", value: attempt.verifier),
        ]
        request.httpBody = Data((form.percentEncodedQuery ?? "").utf8)
        let (data, _) = try await session.data(for: request)
        struct Tokens: Decodable { let id_token: String? }
        guard let token = try? JSONDecoder().decode(Tokens.self, from: data).id_token else { throw Failure.noToken }
        return token
    }

    private static func randomString() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return base64URL(Data(bytes))
    }

    static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
