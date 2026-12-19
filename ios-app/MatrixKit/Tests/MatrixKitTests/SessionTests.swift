import XCTest
@testable import MatrixKit

private actor Gate {
    private var release: CheckedContinuation<Void, Never>?
    private var arrival: CheckedContinuation<Void, Never>?
    private(set) var calls = 0
    private(set) var overlapped = false
    private(set) var sawCancellation = false

    func waitForFirst() async {
        if calls == 0 { await withCheckedContinuation { arrival = $0 } }
    }

    func enter() async {
        calls += 1
        if calls == 1 {
            arrival?.resume()
            await withCheckedContinuation { release = $0 }
            sawCancellation = Task.isCancelled
        } else if release != nil {
            overlapped = true
        }
    }

    func resume() {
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
    func testReplacementResetsActionsDuringFollowUp() async {
        for fails in [false, true] {
            let store = MatrixStore()
            let old = SuspendedService(fails: fails)
            store.connect(to: old)
            let action = store.perform { _ in }
            XCTAssertTrue(store.isBusy)
            await old.gate.waitForFirst()
            store.connect(to: MockMatrixClient(latency: .zero))
            XCTAssertFalse(store.isBusy)
            let current = Gate()
            let pending = store.perform { _ in await current.enter() }
            await current.waitForFirst()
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
    func testCancelledAndDuplicateRefresh() async {
        let store = MatrixStore()
        let service = SuspendedService()
        store.connect(to: service)
        let first = Task { await store.refresh() }
        await service.gate.waitForFirst()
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
    func testPollingStopsAndRestartsOnSameSession() async {
        let store = MatrixStore()
        let service = SuspendedService()
        store.connect(to: service)
        let first = Task { await store.poll() }
        await service.gate.waitForFirst()
        store.stopPolling()
        store.stopPolling()
        await service.gate.resume()
        await first.value
        XCTAssertNil(store.state)
        let second = Task { await store.poll() }
        while store.state == nil { await Task.yield() }
        second.cancel()
        await second.value
        let calls = await service.gate.calls
        XCTAssertEqual(calls, 2)
    }

    func testCancelledRequestsPreserveQueue() async throws {
        let gate = Gate()
        let device = FakeDevice()
        let client = MatrixClient(host: "matrix.test") { request in
            await gate.enter()
            return try await device.handle(request)
        }
        let first = Task { try await client.state() }
        await gate.waitForFirst()
        let queued = Task { try await client.reboot() }
        while await client.pendingOperations < 2 { await Task.yield() }
        queued.cancel()
        first.cancel()
        let later = Task { try await client.state() }
        while await client.pendingOperations < 3 { await Task.yield() }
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
