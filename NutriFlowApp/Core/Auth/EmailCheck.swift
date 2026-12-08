import Foundation

/// A light check that an email address is shaped like one ("name@site.com"), to catch typos such
/// as a missing dot before anything is sent. The server and the inbox are the real check.
enum EmailCheck {
    static func isValid(_ text: String) -> Bool {
        let email = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return email.wholeMatch(of: /[^@\s]+@[^@\s.]+(\.[^@\s.]+)*\.[A-Za-z]{2,}/) != nil
    }

    /// Under an email field once something has been typed: nil while it looks right.
    static func problem(_ text: String) -> String? {
        let email = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !isValid(email) else { return nil }
        return "That email doesn’t look complete."
    }
}
