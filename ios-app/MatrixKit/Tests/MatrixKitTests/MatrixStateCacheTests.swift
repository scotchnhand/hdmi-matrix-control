import Foundation
import XCTest
@testable import MatrixKit

final class MatrixStateCacheTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL!

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MatrixStateCacheTests-\(UUID().uuidString)", isDirectory: true)
        fileURL = directory.appendingPathComponent("state.json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    func testRoundTrip() {
        let cache = MatrixStateCache(fileURL: fileURL)
        let state = MockMatrixClient.initialState()

        cache.save(state, key: "demo")

        XCTAssertEqual(cache.load(key: "demo"), state)
    }

    func testMissingFileReturnsNil() {
        let cache = MatrixStateCache(fileURL: fileURL)

        XCTAssertNil(cache.load(key: "demo"))
    }

    func testKeyMismatchReturnsNilAndDeletesFile() {
        let cache = MatrixStateCache(fileURL: fileURL)
        cache.save(MockMatrixClient.initialState(), key: "host:a.local")

        XCTAssertNil(cache.load(key: "host:b.local"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
    }

    func testCorruptFileReturnsNilAndDeletesFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: fileURL)
        let cache = MatrixStateCache(fileURL: fileURL)

        XCTAssertNil(cache.load(key: "demo"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
    }

    func testWrongVersionReturnsNil() throws {
        let cache = MatrixStateCache(fileURL: fileURL)
        cache.save(MockMatrixClient.initialState(), key: "demo")

        // Rewrite the otherwise-valid file with a version this build does not understand.
        let data = try Data(contentsOf: fileURL)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["version"] = 2
        try JSONSerialization.data(withJSONObject: object).write(to: fileURL)

        XCTAssertNil(cache.load(key: "demo"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileURL.path))
    }

    func testSavesIntoMissingNestedDirectory() {
        let nestedURL = directory.appendingPathComponent("a/b/state.json")
        let cache = MatrixStateCache(fileURL: nestedURL)
        let state = MockMatrixClient.initialState()

        cache.save(state, key: "demo")

        XCTAssertEqual(cache.load(key: "demo"), state)
    }

    func testFileHasVersionKeyAndStateOnDisk() throws {
        let cache = MatrixStateCache(fileURL: fileURL)
        cache.save(MockMatrixClient.initialState(), key: "host:a.local")

        let data = try Data(contentsOf: fileURL)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["version", "key", "state"])
        XCTAssertEqual(object["version"] as? Int, 1)
        XCTAssertEqual(object["key"] as? String, "host:a.local")
    }

    func testSaveOverwrites() {
        let cache = MatrixStateCache(fileURL: fileURL)
        let stateA = MockMatrixClient.initialState()
        var stateB = stateA
        stateB.outputs[0].name = "B_Name"

        cache.save(stateA, key: "demo")
        cache.save(stateB, key: "demo")

        XCTAssertEqual(cache.load(key: "demo"), stateB)
    }

    func testKeyNormalizesHostAndDemo() {
        XCTAssertEqual(
            MatrixStateCache.key(host: "Matrix.local", demoMode: false),
            MatrixStateCache.key(host: "matrix.local", demoMode: false)
        )
        XCTAssertEqual(MatrixStateCache.key(host: "anything", demoMode: true), "demo")
        XCTAssertNotEqual(
            MatrixStateCache.key(host: "a", demoMode: false),
            MatrixStateCache.key(host: "b", demoMode: false)
        )
    }
}
