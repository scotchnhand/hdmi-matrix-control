import Foundation
import Network

/// Why the matrix can't be reached from this device, in terms the user can act on.
public enum NetworkIssue: Equatable, Sendable {
    /// No usable network at all.
    case offline
    /// Only cellular data: the matrix is on the home network.
    case cellularOnly
    /// The system is blocking local network access for this app.
    case localNetworkDenied

    public var message: String {
        switch self {
        case .offline:
            "This device isn't on Wi-Fi. Connect to the same network as the matrix."
        case .cellularOnly:
            "This device is using cellular data. Join the Wi-Fi network the matrix is on."
        case .localNetworkDenied:
            "HDMI Matrix can't use your local network. Turn on Local Network access in Settings → Privacy & Security → Local Network."
        }
    }
}

/// The parts of an `NWPath` the app cares about, as plain values so the
/// classification can be tested without a network.
public struct NetworkPathSnapshot: Equatable, Sendable {
    public var isSatisfied: Bool
    public var usesWiFi: Bool
    public var usesWiredEthernet: Bool
    public var usesCellular: Bool
    public var localNetworkDenied: Bool

    public init(
        isSatisfied: Bool,
        usesWiFi: Bool = false,
        usesWiredEthernet: Bool = false,
        usesCellular: Bool = false,
        localNetworkDenied: Bool = false
    ) {
        self.isSatisfied = isSatisfied
        self.usesWiFi = usesWiFi
        self.usesWiredEthernet = usesWiredEthernet
        self.usesCellular = usesCellular
        self.localNetworkDenied = localNetworkDenied
    }

    /// The issue to show, or nil when the path looks usable. A VPN or other
    /// interface counts as usable: the check only blocks cases it can name.
    public var issue: NetworkIssue? {
        if localNetworkDenied { return .localNetworkDenied }
        if !isSatisfied { return .offline }
        if usesCellular && !usesWiFi && !usesWiredEthernet { return .cellularOnly }
        return nil
    }
}

/// Watches the system's network path and streams snapshots of it.
public final class NetworkMonitor: Sendable {
    public let snapshots: AsyncStream<NetworkPathSnapshot>
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "MatrixKit.NetworkMonitor")

    public init() {
        let (stream, continuation) = AsyncStream<NetworkPathSnapshot>.makeStream()
        snapshots = stream
        monitor.pathUpdateHandler = { path in
            continuation.yield(Self.snapshot(from: path))
        }
        continuation.onTermination = { [monitor] _ in monitor.cancel() }
        monitor.start(queue: queue)
    }

    static func snapshot(from path: NWPath) -> NetworkPathSnapshot {
        var denied = false
        if #available(iOS 18.0, macOS 15.0, *) {
            denied = path.unsatisfiedReason == .localNetworkDenied
        }
        return NetworkPathSnapshot(
            isSatisfied: path.status == .satisfied,
            usesWiFi: path.usesInterfaceType(.wifi),
            usesWiredEthernet: path.usesInterfaceType(.wiredEthernet),
            usesCellular: path.usesInterfaceType(.cellular),
            localNetworkDenied: denied
        )
    }
}
