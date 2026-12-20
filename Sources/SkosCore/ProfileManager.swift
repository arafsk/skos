import Foundation

public struct ProfilePaths {
    public let dir: URL
    public let overlay: URL
    public let efiVars: URL
    public let profileJSON: URL
}

public struct ProfileInfo: Codable, Equatable {
    public var baseImageID: String?
    public var overlaySizeBytes: UInt64
    public var overlayDevice: String
    public var created: Date

    public init(baseImageID: String?, overlaySizeBytes: UInt64, overlayDevice: String = "/dev/vdb", created: Date = Date()) {
        self.baseImageID = baseImageID
        self.overlaySizeBytes = overlaySizeBytes
        self.overlayDevice = overlayDevice
        self.created = created
    }
}

/// A "profile" = one user's private changes: overlay disk + boot settings.
public enum ProfileManager {
    public static let defaultOverlaySize: UInt64 = 256 * 1024 * 1024 * 1024   // 256 GiB logical, ~0 real

    /// Creates the profile folder, profile.json and overlay disk if they do not exist yet.
    /// - Parameter template: small pre-formatted ext4 image shipped in the GitHub Release.
    ///   If nil, a blank sparse file is created (the guest then needs to format it; see docs/03).
    public static func ensureProfile(name: String,
                                     overlaySizeBytes: UInt64 = defaultOverlaySize,
                                     template: URL? = nil,
                                     baseImageID: String? = nil) throws -> ProfilePaths {
        let fm = FileManager.default
        let dir = SkosPaths.profileDir(name: name)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let overlay = dir.appendingPathComponent("overlay.img")
        let efiVars = dir.appendingPathComponent("efi-vars.fd")
        let profileJSON = dir.appendingPathComponent("profile.json")

        if !fm.fileExists(atPath: overlay.path) {
            if let t = template, fm.fileExists(atPath: t.path) {
                try DiskManager.clone(from: t, to: overlay)
                // copyItem keeps permissions; make sure we can extend the clone.
                try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: overlay.path)
                try DiskManager.extend(overlay, to: overlaySizeBytes)
            } else {
                try DiskManager.createSparseImage(at: overlay, sizeBytes: overlaySizeBytes)
            }
        }

        var info: ProfileInfo
        if let data = try? Data(contentsOf: profileJSON),
           let existing = try? JSONDecoder().decode(ProfileInfo.self, from: data) {
            info = existing
            if let baseImageID { info.baseImageID = baseImageID }
            info.overlaySizeBytes = overlaySizeBytes
        } else {
            info = ProfileInfo(baseImageID: baseImageID, overlaySizeBytes: overlaySizeBytes)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(info).write(to: profileJSON, options: .atomic)

        return ProfilePaths(dir: dir, overlay: overlay, efiVars: efiVars, profileJSON: profileJSON)
    }

    /// "Reset system": delete the overlay and boot settings so the next start is a clean system.
    public static func resetOverlay(name: String) throws {
        let fm = FileManager.default
        let dir = SkosPaths.profileDir(name: name)
        for file in ["overlay.img", "efi-vars.fd", "profile.json"] {
            let url = dir.appendingPathComponent(file)
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
        }
    }
}
