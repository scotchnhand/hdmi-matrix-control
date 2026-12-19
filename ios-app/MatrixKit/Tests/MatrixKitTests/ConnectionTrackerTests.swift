import Foundation
import XCTest
@testable import MatrixKit

final class ConnectionTrackerTests: XCTestCase {
    private let t0 = ContinuousClock.now

    func testThirdFailureReportsLost() {
        var tracker = ConnectionTracker()
        let down = MatrixError("x", isConnectivity: true)
        tracker.recordFailure(down, now: t0)
        tracker.recordFailure(down, now: t0)
        XCTAssertEqual(tracker.connection, .connecting)
        XCTAssertEqual(tracker.consecutiveFailures, 2)
        XCTAssertEqual(tracker.lastError, "x")

        tracker.recordFailure(down, now: t0)
        XCTAssertEqual(tracker.connection, .lost("x"))
    }

    func testSuccessResets() {
        var tracker = ConnectionTracker()
        for _ in 0..<3 { tracker.recordFailure(MatrixError("x", isConnectivity: true), now: t0) }
        tracker.recordSuccess()
        XCTAssertEqual(tracker.connection, .connected)
        XCTAssertEqual(tracker.consecutiveFailures, 0)
        XCTAssertNil(tracker.lastError)
        XCTAssertNil(tracker.expectOfflineUntil)
    }

    func testExpectedOfflineKeepsConnecting() {
        var tracker = ConnectionTracker()
        tracker.expectOffline(for: .seconds(30), now: t0)
        XCTAssertEqual(tracker.connection, .connecting)

        let down = MatrixError("x", isConnectivity: true)
        for _ in 0..<5 { tracker.recordFailure(down, now: t0) }
        XCTAssertEqual(tracker.connection, .connecting)

        tracker.recordFailure(down, now: t0 + .seconds(31))
        XCTAssertEqual(tracker.connection, .lost("x"))
    }

    func testResetKeepsExpectedOffline() {
        var tracker = ConnectionTracker()
        tracker.expectOffline(for: .seconds(30), now: t0)
        let until = tracker.expectOfflineUntil
        tracker.recordFailure(MatrixError("x", isConnectivity: true), now: t0)
        tracker.reset()
        XCTAssertEqual(tracker.connection, .connecting)
        XCTAssertEqual(tracker.consecutiveFailures, 0)
        XCTAssertNil(tracker.lastError)
        XCTAssertEqual(tracker.expectOfflineUntil, until)
    }

    func testNetworkIssueFailuresDoNotCountTowardLost() {
        var tracker = ConnectionTracker()
        let offline = MatrixError(NetworkIssue.offline.message, isConnectivity: true, networkIssue: .offline)
        for _ in 0..<3 { tracker.recordFailure(offline, now: t0) }
        XCTAssertEqual(tracker.consecutiveFailures, 0)
        XCTAssertEqual(tracker.connection, .connecting)
        XCTAssertEqual(tracker.networkIssue, .offline)
        XCTAssertEqual(tracker.lastError, NetworkIssue.offline.message)
    }

    func testPathIssueStopsPolling() {
        var tracker = ConnectionTracker()
        tracker.recordSuccess()
        tracker.setPathIssue(.cellularOnly)
        XCTAssertFalse(tracker.shouldPoll)
        XCTAssertEqual(tracker.connection, .connecting)
        XCTAssertEqual(tracker.lastError, NetworkIssue.cellularOnly.message)

        tracker.setPathIssue(nil)
        XCTAssertTrue(tracker.shouldPoll)
        XCTAssertNil(tracker.lastError)
    }

    func testSuccessClearsRequestIssue() {
        var tracker = ConnectionTracker()
        tracker.recordFailure(MatrixError("x", isConnectivity: true, networkIssue: .offline), now: t0)
        XCTAssertEqual(tracker.networkIssue, .offline)
        tracker.recordSuccess()
        XCTAssertNil(tracker.networkIssue)
    }

    func testActionFailure() {
        var tracker = ConnectionTracker()
        tracker.recordSuccess()

        tracker.actionFailed(MatrixError("down", isConnectivity: true))
        XCTAssertEqual(tracker.connection, .lost("down"))

        tracker = ConnectionTracker()
        tracker.recordSuccess()
        tracker.actionFailed(MatrixError("bad name"))
        XCTAssertEqual(tracker.connection, .connected, "a rejected request isn't a connection loss")

        tracker = ConnectionTracker()
        tracker.recordSuccess()
        tracker.actionFailed(URLError(.unknown))
        if case .lost = tracker.connection {} else {
            XCTFail("a non-MatrixError is treated as a connectivity failure")
        }
    }
}
