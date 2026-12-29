import Foundation
import Testing
@testable import NutriFlowApp

/// A fake API for one test: answers with `respond` and keeps the last request it got.
/// Each server has its own host, so tests running in parallel never share one.
nonisolated final class StubServer: @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var servers: [String: StubServer] = [:]

    let host = "\(UUID().uuidString).test"
    private let respond: @Sendable (URLRequest) -> (Int, Data)
    private var received: URLRequest?
    /// How long an answer takes to arrive; the server has already done its part by then.
    var delay: @Sendable (URLRequest) -> TimeInterval = { _ in 0 }

    init(_ respond: @escaping @Sendable (URLRequest) -> (Int, Data)) {
        self.respond = respond
        Self.lock.withLock { Self.servers[host] = self }
    }

    convenience init(status: Int, json: String) {
        self.init { _ in (status, Data(json.utf8)) }
    }

    @MainActor var client: APIClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        return APIClient(baseURL: URL(string: "https://\(host)")!, session: URLSession(configuration: configuration))
    }

    var lastRequest: URLRequest? { Self.lock.withLock { received } }

    /// The last request's JSON body as a string dictionary.
    func lastBody() throws -> [String: String] {
        try JSONDecoder().decode([String: String].self, from: try #require(lastRequest?.httpBody))
    }

    /// The last request's JSON body, for bodies with numbers.
    func lastBodyObject() throws -> [String: Any] {
        let object = try JSONSerialization.jsonObject(with: try #require(lastRequest?.httpBody))
        return try #require(object as? [String: Any])
    }

    fileprivate static func delay(of request: URLRequest) -> TimeInterval {
        lock.withLock { servers[request.url?.host ?? ""] }?.delay(request) ?? 0
    }

    fileprivate static func handle(_ request: URLRequest) -> (Int, Data) {
        guard let server = lock.withLock({ servers[request.url?.host ?? ""] }) else { return (500, Data()) }
        lock.withLock { server.received = request }
        return server.respond(request)
    }
}

nonisolated final class StubURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        // URLProtocol moves the body to a stream; read it back so tests can inspect it.
        var request = request
        if let stream = request.httpBodyStream {
            stream.open()
            var body = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                guard count > 0 else { break }
                body.append(buffer, count: count)
            }
            stream.close()
            request.httpBody = body
        }

        let (status, data) = StubServer.handle(request)
        let delay = StubServer.delay(of: request)
        guard delay > 0 else { return answer(status, data) }
        let answering = Answering(self)
        DispatchQueue.global().asyncAfter(deadline: .now() + delay) { answering.stub.answer(status, data) }
    }

    private struct Answering: @unchecked Sendable {
        let stub: StubURLProtocol
        init(_ stub: StubURLProtocol) { self.stub = stub }
    }

    private func answer(_ status: Int, _ data: Data) {
        // No connection at all, one that dropped before the answer, and one that never came.
        let failures: [Int: URLError.Code] = [0: .notConnectedToInternet, -1: .networkConnectionLost, -2: .timedOut]
        if let code = failures[status] {
            client?.urlProtocol(self, didFailWithError: URLError(code))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
}
