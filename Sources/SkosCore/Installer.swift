import Foundation

public struct InstallProgress: Equatable, Sendable {
    public enum Stage: String, Equatable, Sendable {
        case fetchingManifest
        case downloadingImage
        case downloadingTemplate
        case joining
        case unpackingImage
        case unpackingTemplate
        case verifying
        case finished
    }

    public let stage: Stage
    public let message: String
    public let fraction: Double?
    public let bytesDone: Int64
    public let bytesTotal: Int64

    public init(stage: Stage, message: String, fraction: Double?, bytesDone: Int64 = 0, bytesTotal: Int64 = 0) {
        self.stage = stage
        self.message = message
        self.fraction = fraction
        self.bytesDone = bytesDone
        self.bytesTotal = bytesTotal
    }
}

/// An installed base image on this Mac.
public struct InstalledImage {
    public let manifest: BaseImageManifest
    public let dir: URL
    public let baseImage: URL
    public let overlayTemplate: URL?

    public static func find() -> InstalledImage? {
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: SkosPaths.images, includingPropertiesForKeys: nil) else {
            return nil
        }
        for dir in dirs.sorted(by: { $0.path < $1.path }) {
            let manifestURL = dir.appendingPathComponent("manifest.json")
            let base = dir.appendingPathComponent("base.img")
            guard fm.fileExists(atPath: manifestURL.path),
                  fm.fileExists(atPath: base.path),
                  let data = try? Data(contentsOf: manifestURL),
                  let manifest = try? BaseImageManifest.decode(from: data) else { continue }
            let template = dir.appendingPathComponent("overlay-template.img")
            return InstalledImage(manifest: manifest,
                                  dir: dir,
                                  baseImage: base,
                                  overlayTemplate: fm.fileExists(atPath: template.path) ? template : nil)
        }
        return nil
    }
}

public enum Installer {
    /// Downloads, verifies, joins and unpacks everything needed for `manifest`.
    /// Safe to call again: verified files already on disk are reused.
    public static func install(manifest: BaseImageManifest,
                               progress: @escaping (InstallProgress) -> Void) async throws {
        let fm = FileManager.default
        let dir = SkosPaths.baseDir(id: manifest.id)
        let downloads = dir.appendingPathComponent("downloads", isDirectory: true)
        try fm.createDirectory(at: downloads, withIntermediateDirectories: true)

        let imageParts = manifest.parts
        guard !imageParts.isEmpty else {
            throw DownloadError.wrongSize(file: "manifest.json", expected: 1, actual: 0)
        }
        let totalDownload = imageParts.reduce(Int64(0)) { $0 + $1.size }
        let totalNeeded = totalDownload + (manifest.overlayTemplate?.size ?? 0) + manifest.imageSize
        try Downloader.checkFreeSpace(at: dir, needed: totalNeeded)

        // 1. Download the image parts (resumable, checksum per part).
        var completed: Int64 = 0
        var partFiles: [URL] = []
        for (index, part) in imageParts.enumerated() {
            let dest = downloads.appendingPathComponent(String(format: "image.part-%03d", index))
            let base = completed
            try await Downloader.downloadVerified(part: part, to: dest) { p in
                let done = base + p.bytesDownloaded
                progress(InstallProgress(stage: .downloadingImage,
                                         message: "Downloading Ubuntu",
                                         fraction: totalDownload > 0 ? Double(done) / Double(totalDownload) : nil,
                                         bytesDone: done, bytesTotal: totalDownload))
            }
            completed += part.size
            partFiles.append(dest)
        }

        // 2. Download the small overlay template (if present).
        var templateGZ: URL?
        if let template = manifest.overlayTemplate {
            let dest = downloads.appendingPathComponent("overlay-template.img.gz")
            try await Downloader.downloadVerified(part: template, to: dest) { p in
                progress(InstallProgress(stage: .downloadingTemplate,
                                         message: "Downloading the disk template",
                                         fraction: p.fraction,
                                         bytesDone: p.bytesDownloaded, bytesTotal: p.totalBytes))
            }
            templateGZ = dest
        }

        // 3. Join parts into one .img.gz.
        let combined = downloads.appendingPathComponent("image.img.gz")
        if fm.fileExists(atPath: combined.path) { try fm.removeItem(at: combined) }
        guard fm.createFile(atPath: combined.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let outHandle = try FileHandle(forWritingTo: combined)
        var joined: Int64 = 0
        do {
            for part in partFiles {
                let inHandle = try FileHandle(forReadingFrom: part)
                defer { try? inHandle.close() }
                while true {
                    let chunk = try inHandle.read(upToCount: 4 * 1024 * 1024) ?? Data()
                    if chunk.isEmpty { break }
                    try outHandle.write(contentsOf: chunk)
                    joined += Int64(chunk.count)
                    progress(InstallProgress(stage: .joining, message: "Preparing the download",
                                             fraction: totalDownload > 0 ? Double(joined) / Double(totalDownload) : nil,
                                             bytesDone: joined, bytesTotal: totalDownload))
                }
            }
            try outHandle.close()
        } catch {
            try? outHandle.close()
            throw error
        }

        // 4. Decompress the image into base.img.tmp with live progress.
        let tmpImage = dir.appendingPathComponent("base.img.tmp")
        if fm.fileExists(atPath: tmpImage.path) { try fm.removeItem(at: tmpImage) }
        let imageTotal = manifest.imageSize
        try await gunzip(source: combined, destination: tmpImage, expectedOutputSize: imageTotal) { written in
            let frac: Double? = imageTotal > 0 ? min(1, Double(written) / Double(imageTotal)) : nil
            progress(InstallProgress(stage: .unpackingImage, message: "Unpacking Ubuntu",
                                     fraction: frac, bytesDone: written, bytesTotal: imageTotal))
        }

        // 5. Verify the decompressed image.
        progress(InstallProgress(stage: .verifying, message: "Checking the download", fraction: nil))
        let actualSize = Int64(try DiskManager.logicalBytes(of: tmpImage))
        guard actualSize == manifest.imageSize else {
            try? fm.removeItem(at: tmpImage)
            throw DownloadError.wrongSize(file: "base.img", expected: manifest.imageSize, actual: actualSize)
        }
        let actualSHA = try DiskManager.sha256(of: tmpImage)
        guard actualSHA.lowercased() == manifest.imageSha256.lowercased() else {
            try? fm.removeItem(at: tmpImage)
            throw DownloadError.checksumMismatch(file: "base.img", expected: manifest.imageSha256, actual: actualSHA)
        }

        // 6. Install the base image (read-only) and the overlay template.
        let baseImage = SkosPaths.baseImage(id: manifest.id)
        if fm.fileExists(atPath: baseImage.path) { try fm.removeItem(at: baseImage) }
        try fm.moveItem(at: tmpImage, to: baseImage)
        try fm.setAttributes([.posixPermissions: 0o444], ofItemAtPath: baseImage.path)

        if let templateGZ {
            let tmpTemplate = dir.appendingPathComponent("overlay-template.img.tmp")
            if fm.fileExists(atPath: tmpTemplate.path) { try fm.removeItem(at: tmpTemplate) }
            progress(InstallProgress(stage: .unpackingTemplate, message: "Preparing the disk template", fraction: nil))
            try await gunzip(source: templateGZ, destination: tmpTemplate, expectedOutputSize: 0) { _ in }
            let templateDest = dir.appendingPathComponent("overlay-template.img")
            if fm.fileExists(atPath: templateDest.path) { try fm.removeItem(at: templateDest) }
            try fm.moveItem(at: tmpTemplate, to: templateDest)
            try fm.setAttributes([.posixPermissions: 0o644], ofItemAtPath: templateDest.path)
        }

        // 7. Save the manifest next to the image and clean up downloads.
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: dir.appendingPathComponent("manifest.json"), options: .atomic)
        try? fm.removeItem(at: downloads)
        try? fm.removeItem(at: combined)

        progress(InstallProgress(stage: .finished, message: "Ready", fraction: 1))
    }

    /// Runs `/usr/bin/gunzip -c source > destination` and reports uncompressed bytes written.
    public static func gunzip(source: URL,
                              destination: URL,
                              expectedOutputSize: Int64,
                              progress: @escaping (Int64) -> Void) async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if fm.fileExists(atPath: destination.path) { try fm.removeItem(at: destination) }
        guard fm.createFile(atPath: destination.path, contents: nil) else {
            throw CocoaError(.fileWriteUnknown)
        }

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/gunzip")
                proc.arguments = ["-c", source.path]
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = FileHandle.nullDevice
                do {
                    try proc.run()
                } catch {
                    cont.resume(throwing: error)
                    return
                }
                do {
                    let out = try FileHandle(forWritingTo: destination)
                    var written: Int64 = 0
                    while true {
                        let chunk = try pipe.fileHandleForReading.read(upToCount: 4 * 1024 * 1024) ?? Data()
                        if chunk.isEmpty { break }
                        try out.write(contentsOf: chunk)
                        written += Int64(chunk.count)
                        progress(written)
                    }
                    try out.close()
                    try? pipe.fileHandleForReading.close()
                    proc.waitUntilExit()
                    if proc.terminationStatus == 0 {
                        cont.resume()
                    } else {
                        try? FileManager.default.removeItem(at: destination)
                        cont.resume(throwing: DownloadError.gunzipFailed(file: source.lastPathComponent,
                                                                          status: proc.terminationStatus))
                    }
                } catch {
                    try? pipe.fileHandleForReading.close()
                    proc.terminate()
                    try? FileManager.default.removeItem(at: destination)
                    cont.resume(throwing: error)
                }
            }
        }
    }
}
