import XCTest
@testable import SkosCore

final class SkosCoreTests: XCTestCase {
    var tmp: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent("skos-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        SkosPaths.rootOverride = tmp
    }
    override func tearDownWithError() throws {
        SkosPaths.rootOverride = nil
        try? FileManager.default.removeItem(at: tmp)
    }

    func testSparseImageIsBigLogicallySmallPhysically() throws {
        let url = tmp.appendingPathComponent("s.img")
        let size: UInt64 = 1024 * 1024 * 1024
        try DiskManager.createSparseImage(at: url, sizeBytes: size)
        XCTAssertEqual(try DiskManager.logicalBytes(of: url), size)
        XCTAssertLessThan(try DiskManager.allocatedBytes(of: url), 10 * 1024 * 1024)
    }

    func testSha256KnownValue() throws {
        let url = tmp.appendingPathComponent("a.txt")
        try Data("abc".utf8).write(to: url)
        XCTAssertEqual(try DiskManager.sha256(of: url),
                       "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertThrowsError(try DiskManager.verify(url, sha256: "00"))
    }

    func testProfileCreatesOverlayAndResetRemovesIt() throws {
        let p = try ProfileManager.ensureProfile(name: "t", overlaySizeBytes: 64 * 1024 * 1024)
        XCTAssertTrue(FileManager.default.fileExists(atPath: p.overlay.path))
        try ProfileManager.resetOverlay(name: "t")
        XCTAssertFalse(FileManager.default.fileExists(atPath: p.overlay.path))
    }

    func testManifestDecodes() throws {
        let json = """
        {"id":"x","distro":"ubuntu","version":"24.04","arch":"arm64","compression":"gzip",
         "parts":[{"url":"https://example.com/a","sha256":"00","size":1}],
         "imageSha256":"11","imageSize":2,"overlayDevice":"/dev/vdb","overlayTemplate":null}
        """
        let m = try BaseImageManifest.decode(from: Data(json.utf8))
        XCTAssertEqual(m.parts.count, 1)
        XCTAssertEqual(m.overlayDevice, "/dev/vdb")
    }

    func testConfigPointsAtRepo() {
        XCTAssertEqual(SkosConfig.cloneURL, "https://github.com/arafsk/skos.git")
        XCTAssertTrue(SkosConfig.releasesAPI.absoluteString.contains("arafsk/skos"))
    }
}
