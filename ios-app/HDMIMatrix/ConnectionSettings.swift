import Foundation
import MatrixKit
import Observation
import Security

/// Where the matrix is and how to log in. Host/username/demo flag live in
/// UserDefaults; the password lives in the Keychain.
@MainActor
@Observable
final class ConnectionSettings {
    private enum Key {
        static let host = "matrixHost"
        static let username = "matrixUsername"
        static let demoMode = "demoMode"
    }

    private let defaults: UserDefaults
    private let credentials: any Credentials
    private(set) var ready = false
    private(set) var saving = false
    private(set) var errorMessage: String?
    private var loading = false

    private(set) var host: String
    private(set) var username: String
    private(set) var password: String
    private(set) var demoMode: Bool
    /// Bumped on every save so the app reconnects.
    private(set) var revision = 0

    init(defaults: UserDefaults = .standard, credentials: any Credentials = Keychain()) {
        self.credentials = credentials
        self.defaults = defaults
        host = defaults.string(forKey: Key.host) ?? "matrix.local"
        username = defaults.string(forKey: Key.username) ?? "admin"
        password = ""
        // Default to demo mode until the user has configured a real host,
        // so the first launch shows something useful.
        demoMode = defaults.object(forKey: Key.demoMode) as? Bool ?? true
    }

    /// UI tests launch with `-ui-testing`: always the demo matrix, with
    /// throwaway settings so runs are repeatable and never touch real ones.
    static func forLaunch() -> ConnectionSettings {
        guard CommandLine.arguments.contains("-ui-testing") else { return ConnectionSettings() }
        let suite = "HDMIMatrix.UITests"
        UserDefaults().removePersistentDomain(forName: suite)
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: Key.demoMode)
        let settings = ConnectionSettings(defaults: defaults, credentials: DemoCredentials())
        settings.simulatesSlowDemo = CommandLine.arguments.contains("-ui-testing-slow-demo")
        return settings
    }

    /// UI tests only: the demo answers slowly, so a cached state stays on screen long enough to check.
    var simulatesSlowDemo = false

    func load() async {
        guard !loading, !ready else { return }
        loading = true
        defer { loading = false }
        errorMessage = nil
        do {
            password = try await credentials.read() ?? "admin"
            ready = true
        } catch {
            errorMessage = "Couldn’t read the password from Keychain. Unlock your device and try again."
        }
    }

    func clearSaveError() {
        if ready { errorMessage = nil }
    }

    func save(host: String, username: String, password: String, demoMode: Bool) async -> Bool {
        guard ready, !saving else { return false }
        saving = true
        defer { saving = false }
        return await persist(host: host, username: username, password: password, demoMode: demoMode)
    }

    /// Reserve the same slot as a sheet save before dispatching a command
    /// that will change how we reach the device.
    @discardableResult
    func changeDevice(
        using store: MatrixStore,
        host: String? = nil,
        username: String? = nil,
        password: String? = nil,
        expectOffline: Duration? = nil,
        _ command: @escaping (any MatrixService) async throws -> Void
    ) -> Task<Void, Never>? {
        guard ready, !saving else { return nil }
        saving = true
        let generation = store.generation
        let task = store.perform(expectOffline: expectOffline, onSuccess: {
            guard !self.demoMode else { return true }
            let saved = await self.persist(
                host: host ?? self.host, username: username ?? self.username,
                password: password ?? self.password, demoMode: false
            )
            if !saved, store.generation == generation {
                store.errorMessage = "The matrix changed, but the app couldn’t save the new connection. Update it in Connection settings."
            }
            // The old login or address may no longer work. A successful
            // save triggers its own reconnect via revision.
            return false
        }, onFinish: {
            self.saving = false
        }, command)
        if task == nil { saving = false }
        return task
    }

    private func persist(host: String, username: String, password: String, demoMode: Bool) async -> Bool {
        errorMessage = nil
        do {
            try await credentials.write(password)
        } catch {
            errorMessage = "Couldn’t save the password to Keychain. Your settings haven’t changed."
            return false
        }
        self.host = MatrixClient.normalizeHost(host) ?? host.trimmingCharacters(in: .whitespacesAndNewlines)
        self.username = username
        self.password = password
        self.demoMode = demoMode
        defaults.set(self.host, forKey: Key.host)
        defaults.set(username, forKey: Key.username)
        defaults.set(demoMode, forKey: Key.demoMode)
        revision += 1
        return true
    }

    func makeService() -> any MatrixService {
        if demoMode {
            return simulatesSlowDemo ? MockMatrixClient(latency: .seconds(6)) : MockMatrixClient()
        }
        return MatrixClient(host: host, username: username, password: password)
    }
}

protocol Credentials: Actor {
    func read() async throws -> String?
    func write(_ password: String) async throws
}

private actor DemoCredentials: Credentials {
    func read() -> String? { nil }
    func write(_ password: String) throws {
        if CommandLine.arguments.contains("-ui-testing-save-error") {
            throw MatrixError("Simulated Keychain failure")
        }
    }
}

private actor Keychain: Credentials {
    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "HDMIMatrix",
            kSecAttrAccount as String: "matrixPassword",
        ]
    }

    func read() throws -> String? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data,
              let password = String(data: data, encoding: .utf8)
        else { throw MatrixError("Keychain read failed (\(status))") }
        return password
    }

    func write(_ password: String) throws {
        let change = [kSecValueData as String: Data(password.utf8)]
        var status = SecItemUpdate(query as CFDictionary, change as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecValueData as String] = Data(password.utf8)
            item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw MatrixError("Keychain write failed (\(status))") }
    }
}
