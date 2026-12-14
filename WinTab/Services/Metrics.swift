import Foundation
import os

/// Latency measurements, visible in Instruments (os_signpost) and in Console at debug level.
/// Carries durations only, never window or app names.
enum Metrics {
    struct Interval {
        fileprivate let name: StaticString
        fileprivate let state: OSSignpostIntervalState
        fileprivate let start: DispatchTime
    }

    static let subsystem = "app.wintab.WinTab"
    private static let signposter = OSSignposter(subsystem: subsystem, category: "performance")
    private static let logger = Logger(subsystem: subsystem, category: "performance")

    static func begin(_ name: StaticString) -> Interval {
        Interval(name: name, state: signposter.beginInterval(name), start: .now())
    }

    static func end(_ interval: Interval) {
        signposter.endInterval(interval.name, interval.state)
        let milliseconds = Double(DispatchTime.now().uptimeNanoseconds - interval.start.uptimeNanoseconds) / 1e6
        logger.debug("\(interval.name, privacy: .public) \(milliseconds, format: .fixed(precision: 2), privacy: .public) ms")
    }
}
