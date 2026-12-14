import CoreGraphics
import Foundation

/// Assigns `WindowID`s and carries them over when an app replaces the Accessibility
/// reference of what is recognisably the same window.
struct WindowIdentityManager {
    private struct Record {
        var ref: WindowRef
        var pid: pid_t
        var title: String
        var frame: CGRect?
    }

    private var records: [WindowID: Record] = [:]
    private var idsByRef: [WindowRef: WindowID] = [:]
    private var lastID: UInt64 = 0

    func id(for ref: WindowRef) -> WindowID? { idsByRef[ref] }
    func ref(for id: WindowID) -> WindowRef? { records[id]?.ref }
    func refs(pid: pid_t) -> [WindowRef] { records.values.filter { $0.pid == pid }.map(\.ref) }

    /// Returns an identity for every discovered window, in order. Identities of `dead` references
    /// are handed to unambiguous replacements; those left without one are returned as `removed`.
    mutating func reconcile(
        pid: pid_t, discovered: [DiscoveredWindow], dead: Set<WindowRef>
    ) -> (ids: [WindowID], removed: [WindowID]) {
        var orphans = Set(dead.compactMap { idsByRef[$0] })
        var ids: [WindowID] = []

        for window in discovered {
            let id: WindowID
            if let known = idsByRef[window.ref] {
                id = known
            } else if let match = replacement(for: window, among: orphans, competingWith: discovered) {
                orphans.remove(match)
                id = match
            } else {
                lastID += 1
                id = WindowID(rawValue: lastID)
            }
            if let old = records[id]?.ref { idsByRef[old] = nil }
            records[id] = Record(ref: window.ref, pid: pid, title: window.title, frame: window.frame)
            idsByRef[window.ref] = id
            ids.append(id)
        }

        orphans.forEach { remove($0) }
        return (ids, orphans.sorted { $0.rawValue < $1.rawValue })
    }

    mutating func remove(_ id: WindowID) {
        guard let record = records.removeValue(forKey: id) else { return }
        idsByRef[record.ref] = nil
    }

    /// A window replaces an orphan only if both title and frame match and neither side has
    /// another candidate. Anything weaker could merge two different windows.
    private func replacement(
        for window: DiscoveredWindow, among orphans: Set<WindowID>, competingWith discovered: [DiscoveredWindow]
    ) -> WindowID? {
        guard !window.title.isEmpty, window.frame != nil else { return nil }
        let matches = orphans.filter { records[$0]?.title == window.title && records[$0]?.frame == window.frame }
        let rivals = discovered.filter {
            idsByRef[$0.ref] == nil && $0.title == window.title && $0.frame == window.frame
        }
        return matches.count == 1 && rivals.count == 1 ? matches.first : nil
    }
}
