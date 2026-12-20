import Foundation

public enum DownloadError: Error { case badStatus(Int), notHTTP }

/// DRAFT downloader. TODO (Phase 4): resumable downloads, progress reporting,
/// retry with backoff, disk-space check, join parts, gunzip, final checksum.
public enum Downloader {

    public static func fetchManifest(from url: URL) async throws -> BaseImageManifest {
        let (data, response) = try await URLSession.shared.data(from: url)
        try check(response)
        return try BaseImageManifest.decode(from: data)
    }

    /// Downloads one file to `destination` (replacing any existing file).
    public static func download(_ url: URL, to destination: URL) async throws {
        let (tmp, response) = try await URLSession.shared.download(from: url)
        try check(response)
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        try fm.moveItem(at: tmp, to: destination)
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw DownloadError.notHTTP }
        guard (200..<300).contains(http.statusCode) else { throw DownloadError.badStatus(http.statusCode) }
    }
}
