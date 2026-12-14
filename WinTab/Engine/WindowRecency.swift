import Foundation

/// The app's own most-recently-used order, fed by focus events rather than window stacking.
struct WindowRecency {
    /// Most recent first.
    private(set) var order: [WindowID] = []
    private var dates: [WindowID: Date] = [:]

    mutating func touch(_ id: WindowID, at date: Date = Date()) {
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
        dates[id] = date
    }

    /// Adds windows with no activation history below everything already ranked.
    mutating func seed(_ ids: [WindowID]) {
        for id in ids where !order.contains(id) { order.append(id) }
    }

    mutating func remove(_ id: WindowID) {
        order.removeAll { $0 == id }
        dates[id] = nil
    }

    func lastActivated(_ id: WindowID) -> Date? {
        dates[id]
    }

    /// Ranked windows first, then unranked ones in the order given.
    func sorted(_ windows: [WindowInfo]) -> [WindowInfo] {
        let rank = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return windows.enumerated().sorted { a, b in
            let ra = rank[a.element.id] ?? Int.max
            let rb = rank[b.element.id] ?? Int.max
            return ra == rb ? a.offset < b.offset : ra < rb
        }.map(\.element)
    }
}
