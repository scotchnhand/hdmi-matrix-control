import Foundation
import XCTest
@testable import MatrixKit

final class NetworkStatusTests: XCTestCase {
    func testIssueTable() {
        // isSatisfied, wifi, wired, cellular, localDenied -> issue
        let rows: [(NetworkPathSnapshot, NetworkIssue?)] = [
            (.init(isSatisfied: true, localNetworkDenied: true), .localNetworkDenied),
            (.init(isSatisfied: true, usesWiFi: true, usesCellular: true, localNetworkDenied: true), .localNetworkDenied),
            (.init(isSatisfied: false), .offline),
            (.init(isSatisfied: true, usesCellular: true), .cellularOnly),
            (.init(isSatisfied: true, usesWiFi: true, usesCellular: true), nil),
            (.init(isSatisfied: true, usesWiredEthernet: true), nil),
            // VPN or another interface: don't block.
            (.init(isSatisfied: true), nil),
        ]
        for (snapshot, expected) in rows {
            XCTAssertEqual(snapshot.issue, expected, "\(snapshot)")
        }
    }

    func testMessagesAreStable() {
        XCTAssertEqual(
            NetworkIssue.cellularOnly.message,
            "This device is using cellular data. Join the Wi-Fi network the matrix is on."
        )
        XCTAssertTrue(NetworkIssue.localNetworkDenied.message.contains("Local Network"))
    }
}
