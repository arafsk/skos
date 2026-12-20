import Foundation

public enum DownloadError: Error, LocalizedError, Equatable {
    case badStatus(Int)
    case notHTTP
    case checksumMismatch(file: String, expected: String, actual: String)
    case wrongSize(file: String, expected: Int64, actual: Int64)
    case notEnoughSpace(needed: Int64, available: Int64)
    case gunzipFailed(file: String, status: Int32)
    case rangeNotHonoured

    public var errorDescription: String? {
        switch self {
        case .badStatus(let code):
            return "The download server answered with an error (\(code)). Please try again."
        case .notHTTP:
            return "The download server sent an unexpected reply. Please try again."
        case .checksumMismatch(let file, _, _):
            return "The downloaded file \(file) was damaged during download. Please try again."
        case .wrongSize(let file, let expected, let actual):
            return "The downloaded file \(file) has the wrong size (expected \(expected) bytes, got \(actual)). Please try again."
        case .notEnoughSpace(let needed, let available):
            let n = ByteCountFormatter.string(fromByteCount: needed, countStyle: .file)
            let a = ByteCountFormatter.string(fromByteCount: available, countStyle: .file)
            return "There is not enough free disk space. Need \(n), only \(a) free. Free some space and try again."
        case .gunzipFailed(let file, let status):
            return "Could not unpack \(file) (unzip tool stopped with code \(status)). Please try again."
        case .rangeNotHonoured:
            return "The download server does not support resuming. Please try again."
        }
    }
}

public struct DownloadProgress: Sendable {
    public let bytesDownloaded: Int64
    public let totalBytes: Int64

    public init(bytesDownloaded: Int64, totalBytes: Int64) {
        self.bytesDownloaded = bytesDownloaded
        self.totalBytes = totalBytes
    }

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(bytesDownloaded) / Double(totalBytes)))
    }
}

/// Streaming, resumable downloader. Keeps the partial file on disk and asks the
/// server for the remaining bytes with an HTTP Range request on retry.
public final class ResumableDownloader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let destination: URL
    private let expectedTotal: Int64
    private let progress: (DownloadProgress) -> Void

    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var session: URLSession?
    private var handle: FileHandle?
    private var downloaded: Int64 = 0
    private var total: Int64 = 0
    private var finished = false
    private var pendingError: Error?

    private init(destination: URL, expectedTotal: Int64, progress: @escaping (DownloadProgress) -> Void) {
        self.destination = destination
        self.expectedTotal = expectedTotal
        self.progress = progress
    }

    /// Downloads `url` to `destination`, resuming from whatever bytes are already there.
    public static func download(url: URL,
                                to destination: URL,
                                expectedSize: Int64,
                                progress: @escaping (DownloadProgress) -> Void) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        let existing = Int64((try? DiskManager.logicalBytes(of: destination)) ?? 0)
        if existing > expectedSize && expectedSize > 0 {
            try? fm.removeItem(at: destination)
        }
        let sizeNow = Int64((try? DiskManager.logicalBytes(of: destination)) ?? 0)
        let already = min(sizeNow, expectedSize > 0 ? expectedSize : Int64.max)
        let downloader = ResumableDownloader(destination: destination, expectedTotal: expectedSize, progress: progress)
        try await downloader.start(url: url, existingBytes: already)
    }

    private func start(url: URL, existingBytes: Int64) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            lock.lock()
            continuation = cont
            lock.unlock()

            var request = URLRequest(url: url)
            request.setValue("skos-mac/0.1", forHTTPHeaderField: "User-Agent")
            if existingBytes > 0 {
                request.setValue("bytes=\(existingBytes)-", forHTTPHeaderField: "Range")
            }
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 60
            config.timeoutIntervalForResource = 6 * 60 * 60
            config.requestCachePolicy = .reloadIgnoringLocalCacheData
            let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
            lock.lock()
            self.session = session
            self.downloaded = existingBytes
            lock.unlock()
            session.dataTask(with: request).resume()
        }
    }

    private func finish(_ error: Error?) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        let cont = continuation
        continuation = nil
        let s = session
        session = nil
        let h = handle
        handle = nil
        lock.unlock()

        try? h?.close()
        s?.invalidateAndCancel()
        if let error {
            cont?.resume(throwing: error)
        } else {
            cont?.resume()
        }
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                           completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel)
            finish(DownloadError.notHTTP)
            return
        }
        let status = http.statusCode
        lock.lock()
        let current = downloaded
        lock.unlock()

        if status == 416 {
            // Range not satisfiable: the file is probably already complete.
            completionHandler(.cancel)
            finish(nil)
            return
        }
        guard status == 200 || status == 206 else {
            completionHandler(.cancel)
            finish(DownloadError.badStatus(status))
            return
        }

        let fm = FileManager.default
        do {
            if status == 206 {
                if !fm.fileExists(atPath: destination.path) {
                    throw DownloadError.rangeNotHonoured
                }
                handle = try FileHandle(forWritingTo: destination)
                try handle?.seekToEnd()
                let contentLength = http.expectedContentLength
                total = expectedTotal > 0 ? expectedTotal : current + max(contentLength, 0)
            } else {
                // Server sent the whole file from the start.
                if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
                guard fm.createFile(atPath: destination.path, contents: nil) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                handle = try FileHandle(forWritingTo: destination)
                let contentLength = http.expectedContentLength
                total = expectedTotal > 0 ? expectedTotal : max(contentLength, 0)
                lock.lock()
                downloaded = 0
                lock.unlock()
            }
        } catch {
            completionHandler(.cancel)
            finish(error)
            return
        }
        lock.lock()
        let d = downloaded
        let t = total
        lock.unlock()
        progress(DownloadProgress(bytesDownloaded: d, totalBytes: t))
        completionHandler(.allow)
    }

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        guard !finished, let handle else { lock.unlock(); return }
        downloaded += Int64(data.count)
        let d = downloaded
        let t = total
        lock.unlock()
        do {
            try handle.write(contentsOf: data)
        } catch {
            finish(error)
            return
        }
        progress(DownloadProgress(bytesDownloaded: d, totalBytes: t))
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        finish(error)
    }
}

public enum Downloader {
    public static func fetchManifest(from url: URL) async throws -> BaseImageManifest {
        var request = URLRequest(url: url)
        request.setValue("skos-mac/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try BaseImageManifest.decode(from: data)
    }

    public static func fetchLatestBaseRelease() async throws -> GitHubRelease {
        var request = URLRequest(url: SkosConfig.releasesAPI)
        request.setValue("skos-mac/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        try check(response)
        return try ReleaseLocator.latestBaseRelease(from: data)
    }

    public static func latestManifest() async throws -> (release: GitHubRelease, manifest: BaseImageManifest) {
        let release = try await fetchLatestBaseRelease()
        let url = try ReleaseLocator.manifestURL(for: release)
        let manifest = try await fetchManifest(from: url)
        return (release, manifest)
    }

    /// Downloads one file and verifies its size and SHA-256. Safe to call again after an
    /// interruption: already-complete files are kept, partial files are resumed.
    public static func downloadVerified(part: BaseImageManifest.Part,
                                        to destination: URL,
                                        progress: @escaping (DownloadProgress) -> Void) async throws {
        let fm = FileManager.default
        let name = destination.lastPathComponent
        if fm.fileExists(atPath: destination.path) {
            let size = Int64((try? DiskManager.logicalBytes(of: destination)) ?? 0)
            if size == part.size {
                let sha = try? DiskManager.sha256(of: destination)
                if sha?.lowercased() == part.sha256.lowercased() {
                    progress(DownloadProgress(bytesDownloaded: part.size, totalBytes: part.size))
                    return
                }
                // Same size but wrong content: throw it away and start again.
                try? fm.removeItem(at: destination)
            }
            if size > part.size {
                try? fm.removeItem(at: destination)
            }
        }

        let existing = Int64((try? DiskManager.logicalBytes(of: destination)) ?? 0)
        let needed = max(0, part.size - existing)
        try checkFreeSpace(at: destination, needed: needed)

        var lastError: Error?
        for attempt in 0..<3 {
            do {
                try await ResumableDownloader.download(url: part.url, to: destination,
                                                       expectedSize: part.size, progress: progress)
                lastError = nil
                break
            } catch let error as URLError where attempt < 2 {
                lastError = error
                try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 * (attempt + 1)))
            } catch {
                throw error
            }
        }
        if let lastError { throw lastError }

        let actualSize = Int64(try DiskManager.logicalBytes(of: destination))
        guard actualSize == part.size else {
            try? fm.removeItem(at: destination)
            throw DownloadError.wrongSize(file: name, expected: part.size, actual: actualSize)
        }
        let actualSha = try DiskManager.sha256(of: destination)
        guard actualSha.lowercased() == part.sha256.lowercased() else {
            try? fm.removeItem(at: destination)
            throw DownloadError.checksumMismatch(file: name, expected: part.sha256, actual: actualSha)
        }
    }

    public static func checkFreeSpace(at url: URL, needed: Int64) throws {
        guard needed > 0 else { return }
        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let values = try dir.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = values.volumeAvailableCapacityForImportantUsage {
            // Keep a small safety margin (256 MB) for the filesystem.
            let margin: Int64 = 256 * 1024 * 1024
            if available < needed + margin {
                throw DownloadError.notEnoughSpace(needed: needed, available: available)
            }
        }
    }

    private static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw DownloadError.notHTTP }
        guard (200..<300).contains(http.statusCode) else { throw DownloadError.badStatus(http.statusCode) }
    }
}
