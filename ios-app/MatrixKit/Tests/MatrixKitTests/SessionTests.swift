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
