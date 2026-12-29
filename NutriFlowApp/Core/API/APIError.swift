import Foundation

/// Everything that can go wrong talking to the API, with the message the user sees.
enum APIError: Error, Equatable {
    /// The device has no connection.
    case offline
    /// The server did not answer (down, timed out, or the wrong address).
    case unreachable
    /// 401: wrong credentials when logging in, an ended session anywhere else.
    case unauthorized(String)
    /// Any other non-2xx answer, with the server's message when it sent one.
    case server(status: Int, message: String)
    /// A 2xx answer the app could not read.
    case invalidResponse

    static let genericMessage = "Something went wrong. Please try again."

    var message: String {
        switch self {
        case .offline: "You’re offline. Check your connection and try again."
        case .unreachable: "Couldn’t reach NutriFlow. Please try again in a moment."
        case .unauthorized(let message), .server(_, let message): message
        case .invalidResponse: Self.genericMessage
        }
    }

    /// Nothing wrong with what was sent: no connection, no answer, or a server having a bad
    /// moment. Worth sending again later, with the same id, since it may have been saved.
    var isTemporary: Bool {
        switch self {
        case .offline, .unreachable: true
        case .server(let status, _): status == 408 || status == 429 || status >= 500
        case .unauthorized, .invalidResponse: false
        }
    }

    /// The server read it and said no, so sending it again won't help.
    var isRefusal: Bool {
        if case .unauthorized = self { return false }
        return !isTemporary
    }

    /// Reads the backend's error body: `{ message }`, or express-validator's `{ errors: [{ msg }] }`.
    init(status: Int, body: Data) {
        let decoded = try? JSONDecoder().decode(ErrorBody.self, from: body)
        let message = decoded?.message ?? decoded?.errors?.first?.msg ?? Self.genericMessage
        self = status == 401 ? .unauthorized(message) : .server(status: status, message: message)
    }

    init(transport error: any Error) {
        switch (error as? URLError)?.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            self = .offline
        default:
            self = .unreachable
        }
    }

    private struct ErrorBody: Decodable {
        struct Item: Decodable { let msg: String? }
        let message: String?
        let errors: [Item]?
    }
}

extension APIError: LocalizedError {
    var errorDescription: String? { message }
}
