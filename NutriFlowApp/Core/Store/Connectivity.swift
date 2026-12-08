import Network

/// Calls back whenever the phone has a connection (at the start, and each time it comes back),
/// so what was logged offline goes out. Sending with nothing waiting costs nothing.
enum Connectivity {
    static func restored() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { path in
                if path.status == .satisfied { continuation.yield() }
            }
            monitor.start(queue: DispatchQueue(label: "connectivity"))
            continuation.onTermination = { _ in monitor.cancel() }
        }
    }
}
