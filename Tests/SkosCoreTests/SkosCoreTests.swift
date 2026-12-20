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
        let p = try ProfileManager.ensureProfile(name: "t", overlaySizeBytes: 64 * 1024 * 1024, baseImageID: "img-1")
        XCTAssertTrue(FileManager.default.fileExists(atPath: p.overlay.path))
        XCTAssertEqual(try DiskManager.logicalBytes(of: p.overlay), 64 * 1024 * 1024)
        XCTAssertTrue(FileManager.default.fileExists(atPath: p.profileJSON.path))
        let data = try Data(contentsOf: p.profileJSON)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let info = try decoder.decode(ProfileInfo.self, from: data)
        XCTAssertEqual(info.baseImageID, "img-1")
        XCTAssertEqual(info.overlaySizeBytes, 64 * 1024 * 1024)

        try ProfileManager.resetOverlay(name: "t")
        XCTAssertFalse(FileManager.default.fileExists(atPath: p.overlay.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: p.profileJSON.path))
    }

    func testProfileClonesReadOnlyTemplateAndExtends() throws {
        let template = tmp.appendingPathComponent("template.img")
        try Data(repeating: 0xAB, count: 4096).write(to: template)
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: template.path)
        let p = try ProfileManager.ensureProfile(name: "t2", overlaySizeBytes: 8 * 1024 * 1024, template: template)
        XCTAssertEqual(try DiskManager.logicalBytes(of: p.overlay), 8 * 1024 * 1024)
        let head = try FileHandle(forReadingFrom: p.overlay).read(upToCount: 4096)
        XCTAssertEqual(head, Data(repeating: 0xAB, count: 4096))
    }

    func testManifestDecodesAndRoundTrips() throws {
        let json = """
        {"id":"x","distro":"ubuntu","version":"24.04","arch":"arm64","compression":"gzip",
         "parts":[{"url":"https://example.com/a","sha256":"00","size":1}],
         "imageSha256":"11","imageSize":2,"overlayDevice":"/dev/vdb","overlayTemplate":null}
        """
        let m = try BaseImageManifest.decode(from: Data(json.utf8))
        XCTAssertEqual(m.parts.count, 1)
        XCTAssertEqual(m.overlayDevice, "/dev/vdb")
        let encoded = try JSONEncoder().encode(m)
        XCTAssertEqual(try BaseImageManifest.decode(from: encoded), m)
    }

    func testReleaseLocatorPicksNewestBaseRelease() throws {
        let json = """
        [
          {"tag_name":"v0.1.0","name":"app","draft":false,"prerelease":false,
           "assets":[{"name":"manifest.json","browser_download_url":"https://example.com/v-manifest.json"}]},
          {"tag_name":"base-20261221","name":"base","draft":false,"prerelease":false,
           "assets":[{"name":"manifest.json","browser_download_url":"https://example.com/base-manifest.json"}]},
          {"tag_name":"base-20261220","name":"old base","draft":false,"prerelease":false,
           "assets":[{"name":"manifest.json","browser_download_url":"https://example.com/old-manifest.json"}]},
          {"tag_name":"base-20261222","name":"draft","draft":true,"prerelease":false,
           "assets":[{"name":"manifest.json","browser_download_url":"https://example.com/draft-manifest.json"}]}
        ]
        """
        let release = try ReleaseLocator.latestBaseRelease(from: Data(json.utf8))
        XCTAssertEqual(release.tagName, "base-20261221")
        let url = try ReleaseLocator.manifestURL(for: release)
        XCTAssertEqual(url.absoluteString, "https://example.com/base-manifest.json")

        XCTAssertThrowsError(try ReleaseLocator.latestBaseRelease(from: Data("[]".utf8)))
    }

    func testGunzipHelper() async throws {
        let plain = Data(repeating: 0x5A, count: 300_000)
        let plainURL = tmp.appendingPathComponent("plain.bin")
        let gzURL = tmp.appendingPathComponent("plain.bin.gz")
        let outURL = tmp.appendingPathComponent("out.bin")
        try plain.write(to: plainURL)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
        proc.arguments = ["-c", plainURL.path]
        let pipe = Pipe()
        proc.standardOutput = pipe
        try proc.run()
        let gz = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        try gz.write(to: gzURL)

        try await Installer.gunzip(source: gzURL, destination: outURL, expectedOutputSize: Int64(plain.count)) { _ in }
        XCTAssertEqual(try Data(contentsOf: outURL), plain)
    }

    func testConfigPointsAtRepo() {
        XCTAssertEqual(SkosConfig.cloneURL, "https://github.com/arafsk/skos.git")
        XCTAssertTrue(SkosConfig.releasesAPI.absoluteString.contains("arafsk/skos"))
    }
}
