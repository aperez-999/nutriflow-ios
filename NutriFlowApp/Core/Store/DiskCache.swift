import Foundation

/// The last data loaded for an account, kept on the phone so the app opens on it instantly and
/// refreshes in the background. The server stays the source of truth: anything here is replaced
/// by the next load, and it is all removed when the account signs out.
struct DiskCache {
    let directory: URL

    /// The cache of one account, in the app's Caches folder (iOS may clear it when space is low,
    /// which only costs a slower first load).
    static func forAccount(_ id: String) -> DiskCache {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return DiskCache(directory: caches.appending(path: "NutriFlow/\(id)", directoryHint: .isDirectory))
    }

    /// What was logged without a connection and isn't on the server yet. It's the only copy, so
    /// it's kept where iOS never clears it, and stays when a session runs out.
    static func unsent(_ id: String) -> DiskCache {
        DiskCache(directory: URL.applicationSupportDirectory.appending(path: "NutriFlow/\(id)", directoryHint: .isDirectory))
    }

    /// Writes happen here, in order and off the main thread, so saving never holds up the screen.
    private static let writer = DispatchQueue(label: "NutriFlow.DiskCache", qos: .utility)

    func load<Value: Decodable>(_ type: Value.Type, _ key: String) -> Value? {
        Self.writer.sync {}  // Anything still being written lands first.
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        return try? APIClient.decoder.decode(type, from: data)
    }

    func save(_ value: some Encodable, _ key: String) {
        // Encoded now, so it's this moment's copy; written in the background. A failed write
        // only means a slower next launch.
        guard let data = try? APIClient.encoder.encode(value) else { return }
        let directory = directory, url = file(key)
        Self.writer.async {
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    func clear() {
        let directory = directory
        Self.writer.sync { try? FileManager.default.removeItem(at: directory) }
    }

    private func file(_ key: String) -> URL {
        directory.appending(path: "\(key).json")
    }
}
