import AppKit

/// Looks for new versions on GitHub and installs them when the user asks.
///
/// This is the app's only network use: one request for the latest release, at most once a day, and
/// the download itself after "Update Now". Nothing about the user or their windows is sent.
@MainActor
final class UpdateService: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(Release)
        case installing(Release)
        case failed(String, Release?)
    }

    static let repository = "piyushd23/WinTab"
    private static let interval: TimeInterval = 24 * 60 * 60
    private static let lastCheckKey = "lastUpdateCheck"

    @Published private(set) var status = Status.idle

    private let preferences: PreferencesManager
    private let defaults = UserDefaults.standard
    private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    init(preferences: PreferencesManager) {
        self.preferences = preferences
    }

    /// The version that can be installed now, if any.
    var availableRelease: Release? {
        switch status {
        case .available(let release), .failed(_, let release?): return release
        default: return nil
        }
    }

    private var isBusy: Bool {
        switch status {
        case .checking, .installing: return true
        default: return false
        }
    }

    /// Called at moments the app is awake anyway, so no timer is needed.
    func checkIfDue() {
        let last = defaults.object(forKey: Self.lastCheckKey) as? Date ?? .distantPast
        guard preferences.values.checksForUpdates, availableRelease == nil,
              abs(last.timeIntervalSinceNow) > Self.interval else { return }
        check(isQuiet: true)
    }

    /// - Parameter isQuiet: whether to keep problems to itself; nobody asked for this check.
    func check(isQuiet: Bool = false) {
        guard !isBusy else { return }
        status = .checking
        defaults.set(Date(), forKey: Self.lastCheckKey)
        Task {
            do {
                let release = try await latestRelease()
                let current = AppVersion(AppInfo.shortVersion)
                status = current.map { $0 < release.version } == true ? .available(release) : .upToDate
            } catch {
                status = isQuiet ? .idle : .failed(message(for: error), nil)
            }
        }
    }

    func install() {
        guard !isBusy, let release = availableRelease else { return }
        guard let archive = release.archive else {
            NSWorkspace.shared.open(release.page)
            return
        }
        let app = Bundle.main.bundleURL
        status = .installing(release)
        Task {
            do {
                // Before downloading, so the user is not kept waiting for a certain failure.
                guard UpdateInstaller.canReplace(app) else { throw UpdateError.notReplaceable }
                let (file, response) = try await session.download(from: archive)
                defer { try? FileManager.default.removeItem(at: file) }
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.invalidResponse }
                try await Task.detached(priority: .userInitiated) {
                    try UpdateInstaller.install(archive: file, version: release.version, replacing: app)
                }.value
                relaunch(app)
            } catch {
                status = .failed(message(for: error), release)
            }
        }
    }

    func openReleasePage() {
        let latest = URL(string: "https://github.com/\(Self.repository)/releases/latest")
        (availableRelease?.page ?? latest).map { _ = NSWorkspace.shared.open($0) }
    }

    private func latestRelease() async throws -> Release {
        guard let url = URL(string: "https://api.github.com/repos/\(Self.repository)/releases/latest") else {
            throw UpdateError.invalidResponse
        }
        let (data, response) = try await session.data(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              let release = Release(json: data, repository: Self.repository) else { throw UpdateError.invalidResponse }
        return release
    }

    private func message(for error: Error) -> String {
        (error as? UpdateError ?? (error is URLError ? .offline : .damaged)).localizedDescription
    }

    /// A small helper waits for this process to end and then opens the new copy.
    private func relaunch(_ app: URL) {
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [
            "-c", "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; /usr/bin/open \"$2\"",
            "relaunch", String(ProcessInfo.processInfo.processIdentifier), app.path,
        ]
        try? helper.run()
        NSApp.terminate(nil)
    }
}
