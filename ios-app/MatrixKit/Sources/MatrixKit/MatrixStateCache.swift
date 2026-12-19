import Foundation

/// Keeps the last matrix state on disk so the app can show something while it reconnects.
///
/// The file holds the normalized state and a key naming the host (or demo mode) it came from.
/// Credentials are never stored. Any file that is unreadable, has the wrong version, or
/// belongs to a different key is deleted and reported as a miss.
public struct MatrixStateCache: Sendable {
    static let formatVersion = 1

    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `"demo"` in demo mode, otherwise `"host:<lowercased host>"`.
    public static func key(host: String, demoMode: Bool) -> String {
        demoMode ? "demo" : "host:\(host.lowercased())"
    }

    /// The on-disk shape: `{"version":1,"key":…,"state":…}`.
    private struct Envelope: Codable {
        var version: Int
        var key: String
        var state: MatrixState
    }

    /// Returns the cached state only when it matches `key` and this format version.
    /// Returns nil when there is no file, and deletes the file when it is unusable.
    public func load(key: String) -> MatrixState? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: data),
              envelope.version == Self.formatVersion,
              envelope.key == key
        else {
            clear()
            return nil
        }
        return envelope.state
    }

    /// Writes atomically, creating the parent directory if needed. Failures are ignored:
    /// the cache is an optimization, never a reason to fail the app.
    public func save(_ state: MatrixState, key: String) {
        let envelope = Envelope(version: Self.formatVersion, key: key, state: state)
        guard let data = try? JSONEncoder().encode(envelope) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL, options: .atomic)
    }

    public func clear() {
        try? FileManager.default.removeItem(at: fileURL)
    }
}

/// Construct the file cache lazily so directory lookup and any launch
/// preparation run on this actor along with all file access and coding.
public actor DiskStateCache {
    private let create: @Sendable () -> MatrixStateCache
    private lazy var cache = create()

    public init(create: @escaping @Sendable () -> MatrixStateCache) {
        self.create = create
    }

    public func load(key: String) -> MatrixState? { cache.load(key: key) }
    public func save(_ state: MatrixState, key: String) { cache.save(state, key: key) }
}
