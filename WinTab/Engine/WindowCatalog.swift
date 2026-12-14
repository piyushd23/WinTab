import Foundation

/// The in-memory list of known windows, updated from per-app scans and lifecycle events.
///
/// Accessibility lists an app's windows only for the Spaces currently visible, but references
/// obtained earlier keep working. The catalog therefore has to tell "moved out of view because
/// the Space changed" (keep) from "closed or became a background tab" (drop) when a window stops
/// being listed. It does so by counting Space changes: a window missing from a scan taken in the
/// same epoch it was last seen in did not leave because of a Space change.
struct WindowCatalog {
    private struct Entry {
        var info: WindowInfo
        var seenEpoch: Int
        var vanishedAt: Date?
    }

    /// Apps can drop windows from their list moments before the Space change is announced.
    static let spaceChangeGrace: TimeInterval = 2

    private(set) var spaceEpoch = 0
    private(set) var recency = WindowRecency()
    private var identities = WindowIdentityManager()
    private var entries: [WindowID: Entry] = [:]

    /// Windows in no particular priority, but stable between calls.
    var windows: [WindowInfo] {
        entries.values.map { entry in
            var info = entry.info
            info.isReachable = entry.vanishedAt == nil
            info.lastActivated = recency.lastActivated(info.id)
            return info
        }.sorted { $0.id.rawValue < $1.id.rawValue }
    }

    func window(_ id: WindowID) -> WindowInfo? { entries[id]?.info }
    func id(for ref: WindowRef) -> WindowID? { identities.id(for: ref) }
    func ref(for id: WindowID) -> WindowRef? { identities.ref(for: id) }
    func refs(pid: pid_t) -> [WindowRef] { identities.refs(pid: pid) }

    func mostRecentWindow(pid: pid_t) -> WindowID? {
        recency.order.first { entries[$0]?.info.app.pid == pid }
    }

    /// Returns the references seen for the first time.
    @discardableResult
    mutating func apply(_ scan: AppScan, now: Date = Date()) -> [WindowRef] {
        guard scan.isComplete else { return [] }
        let listedCount = scan.listed.count
        let discovered = scan.listed + scan.unlisted
        let new = discovered.map(\.ref).filter { identities.id(for: $0) == nil }

        let result = identities.reconcile(pid: scan.app.pid, discovered: discovered, dead: scan.dead)
        for id in result.removed { forget(id) }

        for (index, (id, window)) in zip(result.ids, discovered).enumerated() {
            let previous = entries[id]
            var entry = Entry(
                info: WindowInfo(
                    id: id, app: scan.app, title: window.title, role: window.role, subrole: window.subrole,
                    isMinimized: window.isMinimized, isFullscreen: window.isFullscreen,
                    frame: window.frame, displayID: window.displayID
                ),
                seenEpoch: previous?.seenEpoch ?? scan.epoch,
                vanishedAt: previous?.vanishedAt
            )
            if index < listedCount || window.isMinimized {
                entry.seenEpoch = scan.epoch
                entry.vanishedAt = nil
            } else if entry.vanishedAt == nil,
                      scan.backgroundTabs.contains(window.ref) || entry.seenEpoch == scan.epoch {
                entry.vanishedAt = now
            }
            entries[id] = entry
        }
        return new
    }

    mutating func spaceDidChange(now: Date = Date()) {
        spaceEpoch += 1
        for (id, entry) in entries {
            if let vanishedAt = entry.vanishedAt, now.timeIntervalSince(vanishedAt) <= Self.spaceChangeGrace {
                entries[id]?.vanishedAt = nil
            }
        }
    }

    mutating func touch(_ id: WindowID, at date: Date = Date()) {
        guard entries[id] != nil else { return }
        recency.touch(id, at: date)
    }

    mutating func seedRecency(_ ids: [WindowID]) {
        recency.seed(ids.filter { entries[$0] != nil })
    }

    mutating func setMinimized(_ isMinimized: Bool, ref: WindowRef) {
        guard let id = identities.id(for: ref) else { return }
        entries[id]?.info.isMinimized = isMinimized
    }

    mutating func setHidden(_ isHidden: Bool, pid: pid_t) {
        for (id, entry) in entries where entry.info.app.pid == pid {
            entries[id]?.info.app.isHidden = isHidden
        }
    }

    mutating func removeWindow(ref: WindowRef) {
        guard let id = identities.id(for: ref) else { return }
        identities.remove(id)
        forget(id)
    }

    mutating func removeApp(pid: pid_t) {
        for (id, entry) in entries where entry.info.app.pid == pid {
            identities.remove(id)
            forget(id)
        }
    }

    private mutating func forget(_ id: WindowID) {
        entries[id] = nil
        recency.remove(id)
    }
}
