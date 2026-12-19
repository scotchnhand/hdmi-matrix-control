import Foundation

/// Decides whether the matrix counts as reachable, from poll and action results.
///
/// Pure logic with no timers or I/O, so the app's failure rules are unit-tested
/// in MatrixKit. The app feeds it results and reads back `connection`.
public struct ConnectionTracker: Equatable, Sendable {
    public enum Connection: Equatable, Sendable {
        case connecting
        case connected
        case lost(String)
    }

    /// Consecutive failed polls before the connection is reported as lost.
    public static let failuresBeforeLost = 3

    public private(set) var connection: Connection = .connecting
    /// Failed polls in a row; reset by any successful read.
    public private(set) var consecutiveFailures = 0
    /// The most recent poll error while still retrying. Cleared by a successful read.
    public private(set) var lastError: String?
    /// While the device is expected to be offline (rebooting, changing IP),
    /// failed polls keep reporting `.connecting`.
    public private(set) var expectOfflineUntil: ContinuousClock.Instant?
    /// A network problem the device itself can see (no Wi-Fi, Local Network denied),
    /// from the path monitor. While set, the app doesn't poll.
    public private(set) var pathIssue: NetworkIssue?
    /// The network cause of the most recent failed request, if it had one.
    private var lastFailureIssue: NetworkIssue?

    public init() {}

    /// The network problem to explain on screen: the path's issue, else the last request's.
    public var networkIssue: NetworkIssue? { pathIssue ?? lastFailureIssue }

    /// Polling stops while the path reports a problem, so no request goes out to a
    /// matrix that can't be reached.
    public var shouldPoll: Bool { pathIssue == nil }

    /// Called on connect. Keeps `expectOfflineUntil` and `pathIssue`: after an IP
    /// change the app reconnects to the new address while the device is still moving.
    public mutating func reset() {
        connection = .connecting
        consecutiveFailures = 0
        lastError = nil
        lastFailureIssue = nil
    }

    /// A poll or read succeeded.
    public mutating func recordSuccess() {
        connection = .connected
        consecutiveFailures = 0
        lastError = nil
        lastFailureIssue = nil
        expectOfflineUntil = nil
    }

    /// A poll failed. A single slow or dropped response is common with the device's
    /// embedded server, so the connection is only reported lost after several in a row.
    public mutating func recordFailure(_ error: Error, now: ContinuousClock.Instant) {
        lastError = error.localizedDescription
        if let issue = (error as? MatrixError)?.networkIssue {
            // A known network cause says nothing about the matrix, so it doesn't count
            // toward "lost". Show the cause instead.
            lastFailureIssue = issue
            connection = .connecting
            return
        }
        lastFailureIssue = nil
        consecutiveFailures += 1
        if let until = expectOfflineUntil, now < until {
            connection = .connecting
        } else if consecutiveFailures >= Self.failuresBeforeLost {
            connection = .lost(error.localizedDescription)
        }
    }

    /// A user action failed. Only connectivity failures change the connection;
    /// a rejected request (such as an invalid name) leaves it alone.
    public mutating func actionFailed(_ error: Error) {
        if let issue = (error as? MatrixError)?.networkIssue {
            lastFailureIssue = issue
            connection = .connecting
        } else if (error as? MatrixError)?.isConnectivity ?? true {
            connection = .lost(error.localizedDescription)
        }
    }

    /// The path monitor reports a problem (`issue`) or clears it (`nil`).
    public mutating func setPathIssue(_ issue: NetworkIssue?) {
        pathIssue = issue
        if let issue {
            connection = .connecting
            lastError = issue.message
        } else {
            lastError = nil
        }
    }

    /// The next command takes the device offline (reboot, IP change): show
    /// "connecting" for failed polls until `duration` has passed.
    public mutating func expectOffline(for duration: Duration, now: ContinuousClock.Instant) {
        expectOfflineUntil = now + duration
        connection = .connecting
    }
}
