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

    func load<Value: Decodable>(_ type: Value.Type, _ key: String) -> Value? {
        guard let data = try? Data(contentsOf: file(key)) else { return nil }
        return try? APIClient.decoder.decode(type, from: data)
    }

    func save(_ value: some Encodable, _ key: String) {
        // A failed write only means a slower next launch.
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        guard let data = try? APIClient.encoder.encode(value) else { return }
        try? data.write(to: file(key), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func file(_ key: String) -> URL {
        directory.appending(path: "\(key).json")
    }
}
