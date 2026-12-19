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

    public init() {}

    /// Called on connect. Keeps `expectOfflineUntil`: after an IP change the app
    /// reconnects to the new address while the device is still moving.
    public mutating func reset() {
        connection = .connecting
        consecutiveFailures = 0
        lastError = nil
    }

    /// A poll or read succeeded.
    public mutating func recordSuccess() {
        connection = .connected
        consecutiveFailures = 0
        lastError = nil
        expectOfflineUntil = nil
    }

    /// A poll failed. A single slow or dropped response is common with the device's
    /// embedded server, so the connection is only reported lost after several in a row.
    public mutating func recordFailure(_ error: Error, now: ContinuousClock.Instant) {
        consecutiveFailures += 1
        lastError = error.localizedDescription
        if let until = expectOfflineUntil, now < until {
            connection = .connecting
        } else if consecutiveFailures >= Self.failuresBeforeLost {
            connection = .lost(error.localizedDescription)
        }
    }

    /// A user action failed. Only connectivity failures change the connection;
    /// a rejected request (such as an invalid name) leaves it alone.
    public mutating func actionFailed(_ error: Error) {
        if (error as? MatrixError)?.isConnectivity ?? true {
            connection = .lost(error.localizedDescription)
        }
    }

    /// The next command takes the device offline (reboot, IP change): show
    /// "connecting" for failed polls until `duration` has passed.
    public mutating func expectOffline(for duration: Duration, now: ContinuousClock.Instant) {
        expectOfflineUntil = now + duration
        connection = .connecting
    }
}
