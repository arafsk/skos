import Foundation

/// Describes one downloadable base image. Must match docs/04-BASE-IMAGE-PIPELINE.md.
public struct BaseImageManifest: Codable, Equatable {
    public struct Part: Codable, Equatable {
        public let url: URL
        public let sha256: String
        public let size: Int64
        public init(url: URL, sha256: String, size: Int64) {
            self.url = url; self.sha256 = sha256; self.size = size
        }
    }

    public let id: String
    public let distro: String
    public let version: String
    public let arch: String
    public let compression: String          // "gzip"
    public let parts: [Part]
    public let imageSha256: String          // checksum of the decompressed image
    public let imageSize: Int64
    public let overlayDevice: String        // e.g. "/dev/vdb"
    public let overlayTemplate: Part?

    public init(id: String, distro: String, version: String, arch: String,
                compression: String, parts: [Part], imageSha256: String,
                imageSize: Int64, overlayDevice: String, overlayTemplate: Part?) {
        self.id = id; self.distro = distro; self.version = version; self.arch = arch
        self.compression = compression; self.parts = parts; self.imageSha256 = imageSha256
        self.imageSize = imageSize; self.overlayDevice = overlayDevice
        self.overlayTemplate = overlayTemplate
    }

    public static func decode(from data: Data) throws -> BaseImageManifest {
        try JSONDecoder().decode(BaseImageManifest.self, from: data)
    }
}
