import Foundation

/// A MAJOR.MINOR.PATCH version. Accepts a leading "v", as used in git tags.
struct AppVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ string: String) {
        let text = string.hasPrefix("v") ? String(string.dropFirst()) : string
        let parts = text.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard parts.count == 3, parts.allSatisfy({ $0 != nil && $0! >= 0 }) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    static func < (a: AppVersion, b: AppVersion) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}

/// A published version, read from GitHub's "latest release" response.
struct Release: Equatable {
    let version: AppVersion
    /// The release page, for reading the notes or downloading by hand.
    let page: URL
    /// The zipped app. Nil when the release has none, in which case only the page can be offered.
    let archive: URL?

    init?(json: Data, repository: String) {
        struct Response: Decodable {
            struct Asset: Decodable {
                let name: String
                let browser_download_url: URL
            }
            let tag_name: String
            let html_url: URL
            let assets: [Asset]
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: json),
              let version = AppVersion(response.tag_name),
              Self.isTrusted(response.html_url, repository) else { return nil }
        self.version = version
        page = response.html_url
        archive = response.assets.first { $0.name == "WinTab-\(version).app.zip" }?.browser_download_url
            .trusted(repository)
    }

    fileprivate static func isTrusted(_ url: URL, _ repository: String) -> Bool {
        url.absoluteString.hasPrefix("https://github.com/\(repository)/releases/")
    }
}

private extension URL {
    func trusted(_ repository: String) -> URL? { Release.isTrusted(self, repository) ? self : nil }
}
