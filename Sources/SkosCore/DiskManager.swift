import Foundation
import CryptoKit

public enum DiskError: Error, Equatable {
    case alreadyExists(String)
    case createFailed(String)
    case checksumMismatch(expected: String, actual: String)
}

/// Helpers for the sparse overlay disk and for verifying downloads.
public enum DiskManager {

    /// Creates an empty file whose *logical* size is `sizeBytes` but which uses
    /// almost no real disk space until data is written (a "sparse" file).
    public static func createSparseImage(at url: URL, sizeBytes: UInt64) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard !fm.fileExists(atPath: url.path) else { throw DiskError.alreadyExists(url.path) }
        guard fm.createFile(atPath: url.path, contents: nil) else { throw DiskError.createFailed(url.path) }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: sizeBytes)
    }

    /// Extends a file's logical size (used after cloning the small overlay template).
    public static func extend(_ url: URL, to sizeBytes: UInt64) throws {
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: sizeBytes)
    }

    public static func logicalBytes(of url: URL) throws -> UInt64 {
        let attrs = try FileManager.default.attributesOfItem(atPath: url.path)
        return (attrs[.size] as? NSNumber)?.uint64Value ?? 0
    }

    /// Real space used on disk (what grows over time).
    public static func allocatedBytes(of url: URL) throws -> UInt64 {
        let v = try url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey])
        return UInt64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
    }

    /// Copy a file. On APFS this is an instant copy-on-write clone.
    public static func clone(from src: URL, to dst: URL) throws {
        try FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: src, to: dst)
    }

    public static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = try handle.read(upToCount: 4 * 1024 * 1024) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public static func verify(_ url: URL, sha256 expected: String) throws {
        let actual = try sha256(of: url)
        guard actual.lowercased() == expected.lowercased() else {
            throw DiskError.checksumMismatch(expected: expected, actual: actual)
        }
    }
}
