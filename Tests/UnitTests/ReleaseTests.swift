import Foundation
import Testing
@testable import WinTab

@Suite struct ReleaseTests {
    private func release(tag: String = "v1.2.0", asset: String = "WinTab-1.2.0.app.zip", host: String = "https://github.com/me/WinTab") -> Release? {
        let json = """
        {"tag_name":"\(tag)","html_url":"\(host)/releases/tag/\(tag)","body":"Notes",
         "assets":[{"name":"WinTab-1.2.0.dmg","browser_download_url":"\(host)/releases/download/\(tag)/WinTab-1.2.0.dmg"},
                   {"name":"\(asset)","browser_download_url":"\(host)/releases/download/\(tag)/\(asset)"}]}
        """
        return Release(json: Data(json.utf8), repository: "me/WinTab")
    }

    @Test func versionsCompareNumerically() throws {
        #expect(try #require(AppVersion("1.9.0")) < #require(AppVersion("v1.10.0")))
        #expect(try #require(AppVersion("1.9.9")) < #require(AppVersion("2.0.0")))
        #expect(AppVersion("v1.2.3") == AppVersion("1.2.3"))
    }

    @Test(arguments: ["", "1.2", "1.2.x", "1.2.3.4", "1.-2.3", "dev", "v1.2.3-beta"])
    func invalidVersionsAreRejected(_ text: String) {
        #expect(AppVersion(text) == nil)
    }

    @Test func readsTheZippedAppFromARelease() throws {
        let release = try #require(release())
        #expect(release.version.description == "1.2.0")
        #expect(release.archive?.lastPathComponent == "WinTab-1.2.0.app.zip")
    }

    @Test func releaseWithoutAMatchingArchiveStillHasAPage() {
        #expect(release(asset: "Other.zip")?.archive == nil)
        #expect(release(asset: "Other.zip")?.page != nil)
    }

    @Test func otherSitesAndNonsenseAreRejected() {
        #expect(release(host: "https://example.com/me/WinTab") == nil)
        #expect(release(host: "http://github.com/me/WinTab") == nil)
        #expect(release(tag: "nightly") == nil)
        #expect(Release(json: Data("{}".utf8), repository: "me/WinTab") == nil)
    }
}
