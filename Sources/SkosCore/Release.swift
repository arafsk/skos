import Foundation

public struct ReleaseAsset: Codable, Equatable {
    public let name: String
    public let browserDownloadURL: URL

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
    }

    public init(name: String, browserDownloadURL: URL) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
    }
}

public struct GitHubRelease: Codable, Equatable {
    public let tagName: String
    public let name: String?
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [ReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case draft
        case prerelease
        case assets
    }

    public init(tagName: String, name: String?, draft: Bool, prerelease: Bool, assets: [ReleaseAsset]) {
        self.tagName = tagName
        self.name = name
        self.draft = draft
        self.prerelease = prerelease
        self.assets = assets
    }

    public func asset(named assetName: String) -> ReleaseAsset? {
        assets.first { $0.name == assetName }
    }
}

public enum ReleaseError: Error, LocalizedError, Equatable {
    case noBaseRelease
    case missingManifest(tag: String)

    public var errorDescription: String? {
        switch self {
        case .noBaseRelease:
            return "No Ubuntu image is available to download yet. Please try again later."
        case .missingManifest(let tag):
            return "The Ubuntu download for \(tag) is incomplete (manifest.json is missing)."
        }
    }
}

public enum ReleaseLocator {
    /// Picks the newest non-draft release whose tag starts with "base-".
    /// GitHub returns releases newest first, so the first match wins.
    public static func latestBaseRelease(from data: Data) throws -> GitHubRelease {
        let releases = try JSONDecoder().decode([GitHubRelease].self, from: data)
        guard let release = releases.first(where: {
            !$0.draft && $0.tagName.hasPrefix(SkosConfig.baseReleaseTagPrefix)
        }) else {
            throw ReleaseError.noBaseRelease
        }
        return release
    }

    public static func manifestURL(for release: GitHubRelease) throws -> URL {
        guard let asset = release.asset(named: "manifest.json") else {
            throw ReleaseError.missingManifest(tag: release.tagName)
        }
        return asset.browserDownloadURL
    }
}
