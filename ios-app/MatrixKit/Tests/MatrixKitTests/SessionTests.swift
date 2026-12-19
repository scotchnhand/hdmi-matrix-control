import XCTest
@testable import MatrixKit

private struct TimedOut: Error {}

private func eventually(
    file: StaticString = #filePath, line: UInt = #line,
    _ condition: () async -> Bool
) async throws {
    let deadline = ContinuousClock.now + .seconds(3)
    while !(await condition()) {
        guard ContinuousClock.now < deadline else {
            XCTFail("Timed out waiting for condition", file: file, line: line)
            throw TimedOut()
        }
        try await Task.sleep(for: .milliseconds(1))
    }
}

private actor Gate {
    private var release: CheckedContinuation<Void, Never>?
    private var open = false
    private(set) var calls = 0
    private(set) var overlapped = false
    private(set) var sawCancellation = false

    func waitForFirst() async throws {
        try await eventually { self.calls > 0 }
    }

    func enter() async {
        calls += 1
        if calls == 1, !open {
            await withCheckedContinuation { release = $0 }
            sawCancellation = Task.isCancelled
        } else if release != nil {
            overlapped = true
        }
    }

    func resume() {
        open = true
        release?.resume()
        release = nil
    }
}

private struct SuspendedService: MatrixService {
    let gate = Gate()
    var fails = false
    func state() async throws -> MatrixState {
        await gate.enter()
        if fails { throw MatrixError("old failure") }
        return MockMatrixClient.initialState()
    }
    func setRoute(output: Int, input: Int) async throws {}
    func setOutputPower(output: Int, on: Bool) async throws {}
    func rename(_ kind: PortKind, index: Int, name: String) async throws {}
    func setEDID(input: Int, preset: Int) async throws {}
    func setAudio(_ mode: AudioMode, source: AudioSource) async throws {}
    func setNetwork(ip: String, mask: String, gateway: String) async throws {}
    func setCredentials(user: String, password: String) async throws {}
    func reboot() async throws {}
    func factoryReset() async throws {}
}

final class SessionTests: XCTestCase {
    @MainActor
    func testReplacementResetsActionsDuringFollowUp() async throws {
        for fails in [false, true] {
            let store = MatrixStore()
            let old = SuspendedService(fails: fails)
            store.connect(to: old)
            let action = store.perform { _ in }
            XCTAssertTrue(store.isBusy)
            addTeardownBlock { await old.gate.resume() }
            try await old.gate.waitForFirst()
            store.connect(to: MockMatrixClient(latency: .zero))
            XCTAssertFalse(store.isBusy)
            let current = Gate()
            let pending = store.perform { _ in await current.enter() }
            addTeardownBlock { await current.resume() }
            try await current.waitForFirst()
            await old.gate.resume()
            await action?.value
            XCTAssertEqual(store.pendingActions, 1)
            XCTAssertNil(store.state)
            XCTAssertNil(store.errorMessage)
            await current.resume()
            await pending?.value
            XCTAssertFalse(store.isBusy)
            XCTAssertNotNil(store.state)
        }
    }

    @MainActor
    func testCancelledAndDuplicateRefresh() async throws {
        let store = MatrixStore()
        let service = SuspendedService()
        store.connect(to: service)
        let first = Task { await store.refresh() }
        addTeardownBlock { await service.gate.resume() }
        try await service.gate.waitForFirst()
        await store.refresh()
        first.cancel()
        await service.gate.resume()
        await first.value
        XCTAssertNil(store.state)
        XCTAssertEqual(store.consecutiveFailures, 0)
        await store.refresh()
        XCTAssertNotNil(store.state)
        let calls = await service.gate.calls
        XCTAssertEqual(calls, 2)
    }

    @MainActor
    func testCancelledOwnerRejectsRecoveryWhileReadDrains() async throws {
        let store = MatrixStore()
        let service = SuspendedService()
        store.connect(to: service, checksNetwork: true)
        let owner = Task { await store.poll() }
        defer { owner.cancel() }
        addTeardownBlock { await service.gate.resume() }
        try await service.gate.waitForFirst()

        owner.cancel()
        store.updateNetwork(.init(isSatisfied: false))
        store.updateNetwork(.init(isSatisfied: true, usesWiFi: true))
        XCTAssertNil(store.recoveryTask)
        await store.recoveryTask?.value
        let calls = await service.gate.calls
        XCTAssertEqual(calls, 1)
        XCTAssertNil(store.state)

        await service.gate.resume()
        await owner.value
        XCTAssertNil(store.state)
        let restarted = Task { await store.poll() }
        defer { restarted.cancel() }
        try await eventually { store.state != nil }
        restarted.cancel()
        await restarted.value
        let total = await service.gate.calls
        XCTAssertEqual(total, 2)
    }

    @MainActor
    func testPollingStopsAndRestartsOnSameSession() async throws {
        let store = MatrixStore()
        let service = SuspendedService()
        store.connect(to: service)
        let first = Task { await store.poll() }
        defer { first.cancel() }
        addTeardownBlock { await service.gate.resume() }
        try await service.gate.waitForFirst()
        store.stopPolling()
        store.stopPolling()
        await service.gate.resume()
        await first.value
        XCTAssertNil(store.state)
        let second = Task { await store.poll() }
        defer { second.cancel() }
        try await eventually { store.state != nil }
        second.cancel()
        await second.value
        let calls = await service.gate.calls
        XCTAssertEqual(calls, 2)
    }

    @MainActor
    func testSameHostReplacementWaitsWhileAnotherHostProceeds() async throws {
        let gate = Gate()
        addTeardownBlock { await gate.resume() }
        let device = FakeDevice()
        let transport: MatrixClient.Transport = { request in
            await gate.enter()
            return try await device.handle(request)
        }
        let store = MatrixStore()
        store.connect(to: MatrixClient(host: "example.test", transport: transport))
        let old = Task { await store.refresh() }
        try await gate.waitForFirst()
        let replacement = MatrixClient(host: "http://EXAMPLE.test:80/", transport: transport)
        store.connect(to: replacement)
        let fresh = Task { await store.refresh() }
        try await eventually {
            if await gate.overlapped { return true }
            return await replacement.pendingOperations == 2
        }
        let other = MatrixStore()
        other.connect(to: FakeDevice().client())
        let unrelated = Task { await other.refresh() }
        try await eventually { other.state != nil }
        await unrelated.value
        let calls = await gate.calls
        XCTAssertEqual(calls, 1)
        XCTAssertNil(store.state)
        await gate.resume()
        await old.value
        await fresh.value
        XCTAssertNotNil(store.state)
        let overlap = await gate.overlapped
        XCTAssertFalse(overlap)
    }

    func testCancelledRequestsPreserveQueue() async throws {
        let gate = Gate()
        let device = FakeDevice()
        let client = MatrixClient(host: "matrix.test") { request in
            await gate.enter()
            return try await device.handle(request)
        }
        let first = Task { try await client.state() }
        addTeardownBlock { await gate.resume() }
        try await gate.waitForFirst()
        let queued = Task { try await client.reboot() }
        try await eventually { await client.pendingOperations >= 2 }
        queued.cancel()
        first.cancel()
        let later = Task { try await client.state() }
        try await eventually { await client.pendingOperations >= 3 }
        await gate.resume()
        do { _ = try await first.value; XCTFail() } catch is CancellationError {}
        do { try await queued.value; XCTFail() } catch is CancellationError {}
        _ = try await later.value
        let cancelled = await gate.sawCancellation
        let overlap = await gate.overlapped
        XCTAssertTrue(cancelled)
        XCTAssertFalse(overlap)
        XCTAssertTrue(device.commandBodies.isEmpty)
        XCTAssertEqual(device.requests.filter { $0.path == "/video.get" }.count, 1)
    }
}

private actor ControlledCache: StateCaching {
    let loads = Gate()
    let saves = Gate()
    private(set) var keys: [String] = []

    func load(key: String) async -> MatrixState? {
        await loads.enter()
        return key == "old" ? MockMatrixClient.initialState() : nil
    }

    func save(_ state: MatrixState, key: String) async {
        await saves.enter()
        keys.append(key)
    }
}

private actor ControlledCredentials: Credentials {
    let writes = Gate()
    var fail = true
    func allow() { fail = false }
    func read() throws -> String? {
        if fail { throw MatrixError("locked") }
        return "original"
    }
    func write(_ password: String) async throws {
        await writes.enter()
        if fail { throw MatrixError("locked") }
    }
}

extension SessionTests {
    @MainActor
    func testCacheOperationsStayOrderedAcrossHosts() async throws {
        let cache = ControlledCache()
        addTeardownBlock {
            await cache.loads.resume()
            await cache.saves.resume()
        }
        let store = MatrixStore(cache: cache)
        let service = MockMatrixClient(latency: .zero)
        store.connect(to: service, cacheKey: "old")
        try await cache.loads.waitForFirst()
        store.connect(to: service, cacheKey: "second")
        await cache.loads.resume()
        await store.cacheTask?.value
        XCTAssertNil(store.state)
        await store.refresh()
        try await cache.saves.waitForFirst()
        store.connect(to: service, cacheKey: "third")
        await store.refresh()
        await cache.saves.resume()
        await store.cacheTask?.value
        let keys = await cache.keys
        XCTAssertEqual(keys, ["second", "third"])
        XCTAssertFalse(store.isShowingCachedState)
    }

    @MainActor
    func testDelayedCacheCannotReplaceLiveState() async throws {
        let cache = ControlledCache()
        addTeardownBlock { await cache.loads.resume() }
        await cache.saves.resume()
        let store = MatrixStore(cache: cache)
        store.connect(to: MockMatrixClient(latency: .zero), cacheKey: "old")
        try await cache.loads.waitForFirst()
        await store.refresh()
        await cache.loads.resume()
        await store.cacheTask?.value
        XCTAssertNotNil(store.state)
        XCTAssertFalse(store.isShowingCachedState)
    }

    @MainActor
    func testCredentialsGatePublication() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let credentials = ControlledCredentials()
        addTeardownBlock { await credentials.writes.resume() }
        let settings = ConnectionSettings(defaults: defaults, credentials: credentials)
        await settings.load()
        XCTAssertFalse(settings.ready)
        XCTAssertNotNil(settings.errorMessage)
        await credentials.allow()
        await settings.load()
        XCTAssertTrue(settings.ready)
        XCTAssertEqual(settings.password, "original")
        await credentials.lock()
        let pending = Task {
            await settings.save(host: "new", username: "user", password: "updated", demoMode: false)
        }
        try await credentials.writes.waitForFirst()
        XCTAssertTrue(settings.saving)
        let store = MatrixStore()
        store.connect(to: MockMatrixClient(latency: .zero))
        XCTAssertNil(settings.changeDevice(using: store, host: "other") { _ in XCTFail() })
        let duplicate = await settings.save(host: "duplicate", username: "", password: "", demoMode: true)
        XCTAssertFalse(duplicate)
        await credentials.writes.resume()
        let result = await pending.value
        XCTAssertFalse(result)
        XCTAssertNotNil(settings.errorMessage)
        XCTAssertNil(defaults.string(forKey: "matrixHost"))
        XCTAssertEqual(settings.host, "matrix.local")
        XCTAssertEqual(settings.username, "admin")
        XCTAssertTrue(settings.demoMode)
        XCTAssertEqual(settings.password, "original")
        XCTAssertEqual(settings.revision, 0)
        await credentials.allow()
        let saved = await settings.save(host: "new", username: "user", password: "updated", demoMode: false)
        XCTAssertTrue(saved)
        XCTAssertEqual(settings.revision, 1)
        XCTAssertEqual(settings.password, "updated")
        XCTAssertEqual(defaults.string(forKey: "matrixHost"), "new")
        XCTAssertNil(settings.errorMessage)
    }
}

private extension ControlledCredentials {
    func lock() { fail = true }
}

extension SessionTests {
    @MainActor
    func testDeviceChangeReservesSettingsAndPreservesSaveWarning() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(false, forKey: "demoMode")
        let credentials = ControlledCredentials()
        await credentials.allow()
        let settings = ConnectionSettings(defaults: defaults, credentials: credentials)
        await settings.load()
        let service = SuspendedService(fails: true)
        await service.gate.resume()
        let store = MatrixStore()
        store.connect(to: service)
        let command = Gate()
        addTeardownBlock {
            await command.resume()
            await credentials.writes.resume()
        }
        await credentials.lock()
        let change = settings.changeDevice(using: store, password: "updated") { _ in
            await command.enter()
        }
        XCTAssertTrue(settings.saving)
        try await command.waitForFirst()
        let saved = await settings.save(host: "other", username: "", password: "", demoMode: true)
        XCTAssertFalse(saved)
        XCTAssertNil(settings.changeDevice(using: store, host: "other") { _ in XCTFail() })
        await command.resume()
        try await credentials.writes.waitForFirst()
        XCTAssertNil(settings.changeDevice(using: store, host: "other") { _ in XCTFail() })
        await credentials.writes.resume()
        await change?.value
        XCTAssertFalse(settings.saving)
        XCTAssertEqual(settings.revision, 0)
        XCTAssertTrue(store.errorMessage?.contains("Connection settings") == true)
        let reads = await service.gate.calls
        XCTAssertEqual(reads, 0)

        let failed = settings.changeDevice(using: store, host: "other") { _ in throw MatrixError("failed") }
        await failed?.value
        XCTAssertFalse(settings.saving)
        let cancelled = settings.changeDevice(using: store, host: "other") { _ in XCTFail() }
        cancelled?.cancel()
        await cancelled?.value
        XCTAssertFalse(settings.saving)
    }
}
