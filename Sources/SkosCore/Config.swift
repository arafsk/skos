import Foundation

/// Where skos downloads its Linux base images from.
public enum SkosConfig {
    public static let githubOwner = "arafsk"
    public static let githubRepo = "skos"
    public static let cloneURL = "https://github.com/arafsk/skos.git"
    public static let releasesAPI = URL(string: "https://api.github.com/repos/arafsk/skos/releases")!
    /// Base images are published under tags like "base-20261220"; app releases use "v*".
    public static let baseReleaseTagPrefix = "base-"
}
