import Foundation

public struct ProfilePaths {
    public let dir: URL
    public let overlay: URL
    public let efiVars: URL
}

/// A "profile" = one user's private changes: overlay disk + boot settings.
public enum ProfileManager {
    public static let defaultOverlaySize: UInt64 = 256 * 1024 * 1024 * 1024   // 256 GiB logical, ~0 real

    /// Creates the profile folder and overlay disk if they do not exist yet.
    /// - Parameter template: small pre-formatted ext4 image shipped in the GitHub Release.
    ///   If nil, a blank sparse file is created (the guest then needs to format it; see docs/03).
    public static func ensureProfile(name: String,
                                     overlaySizeBytes: UInt64 = defaultOverlaySize,
                                     template: URL? = nil) throws -> ProfilePaths {
        let dir = SkosPaths.profileDir(name: name)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let overlay = dir.appendingPathComponent("overlay.img")
        if !FileManager.default.fileExists(atPath: overlay.path) {
            if let t = template, FileManager.default.fileExists(atPath: t.path) {
                try DiskManager.clone(from: t, to: overlay)
                try DiskManager.extend(overlay, to: overlaySizeBytes)
            } else {
                try DiskManager.createSparseImage(at: overlay, sizeBytes: overlaySizeBytes)
            }
        }
        return ProfilePaths(dir: dir, overlay: overlay, efiVars: dir.appendingPathComponent("efi-vars.fd"))
    }

    /// "Reset system": delete the overlay so the next start is a clean system.
    public static func resetOverlay(name: String) throws {
        let overlay = SkosPaths.profileDir(name: name).appendingPathComponent("overlay.img")
        if FileManager.default.fileExists(atPath: overlay.path) {
            try FileManager.default.removeItem(at: overlay)
        }
    }
}
