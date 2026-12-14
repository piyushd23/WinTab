import Foundation
import Security

enum UpdateError: LocalizedError, Equatable {
    case offline
    case invalidResponse
    case noArchive
    case notReplaceable
    case damaged
    case untrusted

    var errorDescription: String? {
        switch self {
        case .offline: return "Could not reach GitHub. Check your internet connection."
        case .invalidResponse: return "GitHub sent an unexpected answer. Try again later."
        case .noArchive: return "This version has to be downloaded by hand."
        case .notReplaceable: return "WinTab cannot replace itself here. Move it to Applications and open it from there."
        case .damaged: return "The download is damaged. Try again."
        case .untrusted: return "The download was not signed by WinTab’s developer, so it was not installed."
        }
    }
}

/// Unpacks, checks and swaps in a new copy of the app. Touches nothing until every check passed.
enum UpdateInstaller {
    /// Replaces the app at `current` with the one in `archive`.
    static func install(archive: URL, version: AppVersion, replacing current: URL) throws {
        let files = FileManager.default
        guard canReplace(current) else { throw UpdateError.notReplaceable }
        // On the same volume as the app, so the final swap is a single rename.
        guard let workspace = try? files.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: current, create: true
        ) else { throw UpdateError.notReplaceable }
        defer { try? files.removeItem(at: workspace) }

        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", archive.path, workspace.path]
        unzip.standardError = FileHandle.nullDevice
        try unzip.run()
        unzip.waitUntilExit()
        let update = workspace.appendingPathComponent("WinTab.app")
        guard unzip.terminationStatus == 0, files.fileExists(atPath: update.path) else { throw UpdateError.damaged }

        try verify(update, isSignedLike: current)
        let info = NSDictionary(contentsOf: update.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleShortVersionString"] as? String == version.description else { throw UpdateError.damaged }

        do {
            _ = try files.replaceItemAt(current, withItemAt: update)
        } catch {
            throw UpdateError.notReplaceable
        }
    }

    /// False on a disk image, in a folder this user cannot change, or when macOS runs a quarantined
    /// app from a temporary read-only copy.
    static func canReplace(_ app: URL) -> Bool {
        !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    /// The new app must be intact and meet the installed app's designated requirement: same
    /// identifier, same certificate. A tampered release therefore cannot be installed.
    static func verify(_ update: URL, isSignedLike current: URL) throws {
        var currentCode: SecStaticCode?
        var updateCode: SecStaticCode?
        var requirement: SecRequirement?
        guard SecStaticCodeCreateWithPath(current as CFURL, [], &currentCode) == errSecSuccess, let currentCode,
              SecCodeCopyDesignatedRequirement(currentCode, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(update as CFURL, [], &updateCode) == errSecSuccess, let updateCode
        else { throw UpdateError.untrusted }
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(updateCode, flags, requirement) == errSecSuccess else {
            throw UpdateError.untrusted
        }
    }
}
