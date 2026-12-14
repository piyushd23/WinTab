import AppKit
import ScreenCaptureKit

/// Takes still previews of windows while the switcher is open. Optional: needs Screen Recording
/// permission and macOS 14. Nothing is captured while the switcher is closed, and images stay in
/// memory only.
@MainActor
final class WindowPreviewService: ObservableObject {
    /// The latest image per window. Kept between uses, so the overlay is never blank at first and
    /// minimized windows, which cannot be captured, show how they last looked.
    @Published private(set) var images: [WindowID: CGImage] = [:]

    private var task: Task<Void, Never>?
    private static let simultaneousCaptures = 4

    static var isSupported: Bool {
        if #available(macOS 14, *) { return true }
        return false
    }

    /// - Parameters:
    ///   - windows: in the order they should be captured.
    ///   - size: pixel bounds each image has to fit in.
    func capture(_ windows: [WindowInfo], fitting size: CGSize) {
        task?.cancel()
        let ids = Set(windows.map(\.id))
        if images.keys.contains(where: { !ids.contains($0) }) { images = images.filter { ids.contains($0.key) } }
        guard #available(macOS 14, *), CGPreflightScreenCaptureAccess() else {
            if !images.isEmpty { images = [:] }
            return
        }

        let interval = Metrics.begin("previews")
        task = Task { [weak self] in
            let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
            guard let content, !Task.isCancelled else { return }
            let candidates = content.windows.filter { $0.windowLayer == 0 }
            let surfaces = candidates.map {
                WindowSurface(pid: $0.owningApplication?.processID ?? 0, title: $0.title ?? "", frame: $0.frame,
                              isOnScreen: $0.isOnScreen)
            }
            let matches = WindowSurface.match(windows.filter { !$0.isMinimized }, to: surfaces)

            await withTaskGroup(of: (WindowID, CGImage?).self) { group in
                var remaining = windows.compactMap { window in
                    matches[window.id].map { (window.id, candidates[$0]) }
                }[...]
                func startNext() {
                    guard !Task.isCancelled, let (id, surface) = remaining.popFirst() else { return }
                    group.addTask { (id, await Self.image(of: surface, fitting: size)) }
                }
                for _ in 0..<Self.simultaneousCaptures { startNext() }
                for await (id, image) in group {
                    if let image, !Task.isCancelled { self?.images[id] = image }
                    startNext()
                }
            }
            Metrics.end(interval)
        }
    }

    /// Stops outstanding captures.
    func stop() {
        task?.cancel()
        task = nil
    }

    func discardAll() {
        stop()
        if !images.isEmpty { images = [:] }
    }

    @available(macOS 14, *)
    nonisolated private static func image(of window: SCWindow, fitting size: CGSize) async -> CGImage? {
        guard window.frame.width > 0, window.frame.height > 0 else { return nil }
        let scale = min(size.width / window.frame.width, size.height / window.frame.height)
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(window.frame.width * scale))
        configuration.height = max(1, Int(window.frame.height * scale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try? await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: configuration
        )
    }
}

/// A capturable window as the window server describes it. Accessibility and the window server share
/// no public identifier, so the two are paired by process, frame and title.
struct WindowSurface: Equatable {
    let pid: pid_t
    let title: String
    let frame: CGRect
    var isOnScreen = true

    /// Maps windows to indices in `surfaces`, trying the strongest evidence first. A window stays
    /// unmatched when in doubt: no preview is better than the preview of a different window.
    static func match(_ windows: [WindowInfo], to surfaces: [WindowSurface]) -> [WindowID: Int] {
        let rules: [(WindowInfo, WindowSurface) -> Bool] = [
            { $1.title == $0.title },
            // Browsers add their own name to the title they report through Accessibility.
            { !$1.title.isEmpty && $0.title.contains($1.title) },
            // Titles can be out of date or missing; position alone has to do.
            { _, _ in true },
        ]
        var result: [WindowID: Int] = [:]
        for rule in rules {
            let free = Set(surfaces.indices).subtracting(result.values)
            var claims: [Int: [WindowID]] = [:]
            for window in windows where result[window.id] == nil {
                guard let frame = window.frame else { continue }
                var candidates = free.filter {
                    surfaces[$0].pid == window.app.pid && isClose(surfaces[$0].frame, frame) && rule(window, surfaces[$0])
                }
                // Some apps keep an invisible twin exactly behind a window; the visible one counts.
                if candidates.count > 1 { candidates = candidates.filter { surfaces[$0].isOnScreen } }
                if candidates.count == 1, let only = candidates.first { claims[only, default: []].append(window.id) }
            }
            for (surface, claimants) in claims where claimants.count == 1 { result[claimants[0]] = surface }
        }
        return result
    }

    private static func isClose(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2
            && abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }
}
