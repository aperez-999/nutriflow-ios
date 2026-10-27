import Foundation

/// The signed-in account: the API token and the user it belongs to.
struct Session: Codable, Equatable {
    let token: String
    var user: User

    /// When the token stops working (sessions last 7 days). Nil if the token can't be read,
    /// in which case the server decides.
    var expiresAt: Date? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var payload = parts[1].replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        payload += String(repeating: "=", count: (4 - payload.count % 4) % 4)
        guard let data = Data(base64Encoded: payload),
              let claims = try? JSONDecoder().decode(Claims.self, from: data) else { return nil }
        return Date(timeIntervalSince1970: claims.exp)
    }

    func isExpired(at now: Date = .now) -> Bool {
        expiresAt.map { $0 <= now } ?? false
    }

    private struct Claims: Decodable { let exp: TimeInterval }
}

/// The last account used on this device, so log in can greet it by name. Not a secret, so it
/// lives in UserDefaults; it stays after signing out until the user taps "Not you?".
struct RememberedAccount: Codable, Equatable {
    let name: String
    let email: String

    private static let key = "rememberedAccount"

    static func load(from defaults: UserDefaults) -> RememberedAccount? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(RememberedAccount.self, from: $0) }
    }

    func save(to defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    static func forget(in defaults: UserDefaults) {
        defaults.removeObject(forKey: key)
    }
}
