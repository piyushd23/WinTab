import AppKit
import os

/// Keeps the window catalog current and hands the engine an ordered, filtered list.
///
/// State lives on the main thread; every Accessibility call runs on worker threads. At most one
/// scan per app is in flight, and requests arriving meanwhile collapse into a single rescan.
@MainActor
final class WindowDiscoveryService: WindowProviding {
    private(set) var isReady = false
    /// Called when the list may have changed outside of a refresh.
    var onChange: (() -> Void)?

    private(set) var catalog = WindowCatalog()
    private let tracker: WindowActivityTracker
    private let filter = WindowFilterEngine()
    private let preferences: () -> Preferences

    private var isRunning = false
    private var focusedID: WindowID?
    private var frontmostPID: pid_t?
    /// While switching, apps briefly report their old focused window; those reports must not
    /// reach the usage history.
    private var pendingActivation: WindowID?

    private var scansInFlight: Set<pid_t> = []
    private var scanWaiters: [pid_t: [() -> Void]] = [:]
    private var rescanWaiters: [pid_t: [() -> Void]] = [:]
    /// Bounded, so a burst of scans cannot spawn a thread per app.
    private let workers: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "WinTab.discovery"
        queue.qualityOfService = .userInitiated
        queue.maxConcurrentOperationCount = 6
        return queue
    }()

    init(tracker: WindowActivityTracker, preferences: @escaping () -> Preferences) {
        self.tracker = tracker
        self.preferences = preferences
    }

    /// Requires Accessibility permission.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        tracker.onActivity = { [weak self] in self?.handle($0) }
        tracker.start()
        refresh { [weak self] in self?.seedRecency() }
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        isReady = false
        tracker.stop()
        catalog = WindowCatalog()
        focusedID = nil
        pendingActivation = nil
    }

    // MARK: WindowProviding

    var currentWindowID: WindowID? { focusedID }

    var eligibleWindows: [WindowInfo] {
        let preferences = preferences()
        let settings = preferences.filterSettings
        let windows = catalog.windows.compactMap { window -> WindowInfo? in
            var window = window
            window.eligibility = filter.evaluate(window, settings: settings)
            return window.eligibility == .eligible ? window : nil
        }
        let recent = catalog.recency.sorted(windows)
        switch preferences.sortOrder {
        case .recentlyUsed:
            return recent
        case .application:
            return recent.enumerated().sorted { a, b in
                switch a.element.app.name.localizedStandardCompare(b.element.app.name) {
                case .orderedAscending: return true
                case .orderedDescending: return false
                case .orderedSame:
                    return (a.element.app.pid, a.offset) < (b.element.app.pid, b.offset)
                }
            }.map(\.element)
        }
    }

    func refresh(completion: @escaping @MainActor () -> Void) {
        guard isRunning else { return completion() }
        let interval = Metrics.begin("discovery")
        // The window server is asked off the main thread, then each app is scanned.
        workers.addOperation { [weak self] in
            let owners = Set(OnScreenWindow.current().map(\.pid))
            DispatchQueue.main.async {
                guard let self, self.isRunning else { return completion() }
                let group = DispatchGroup()
                for app in self.candidates(onScreenOwners: owners) {
                    group.enter()
                    self.scan(app) { group.leave() }
                }
                group.notify(queue: .main) {
                    MainActor.assumeIsolated {
                        Metrics.end(interval)
                        self.isReady = self.isRunning
                        completion()
                    }
                }
            }
        }
    }

    // MARK: Activation bookkeeping

    func activationWillBegin(_ id: WindowID) {
        pendingActivation = id
        catalog.touch(id)
        focusedID = id
    }

    func activationDidEnd(_ id: WindowID) {
        guard pendingActivation == id else { return }
        pendingActivation = nil
        frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        // Learn where focus really ended up, in case the switch did not work.
        if let pid = frontmostPID { rescan(pid) }
    }

    // MARK: Events

    private func handle(_ activity: WindowActivity) {
        switch activity {
        case .appLaunched(let app):
            if app.activationPolicy == .regular { scan(app) }
        case .appTerminated(let pid):
            if frontmostPID == pid { frontmostPID = nil }
            mutate { $0.removeApp(pid: pid) }
        case .appActivated(let app):
            frontmostPID = app.processIdentifier
            if pendingActivation == nil { focusedID = catalog.mostRecentWindow(pid: app.processIdentifier) }
            scan(app)
        case .appVisibilityChanged(let pid, let isHidden):
            mutate { $0.setHidden(isHidden, pid: pid) }
        case .spaceChanged:
            catalog.spaceDidChange()
            refresh { [weak self] in self?.onChange?() }
        case .windowCreated(let pid):
            rescan(pid)
        case .windowFocused(let pid, let ref):
            if let id = catalog.id(for: ref) { noteFocus(id, pid: pid) }
            rescan(pid)
        case .windowMinimized(_, let ref, let isMinimized):
            mutate { $0.setMinimized(isMinimized, ref: ref) }
        case .windowDestroyed(_, let ref):
            mutate { $0.removeWindow(ref: ref) }
        }
    }

    private func mutate(_ change: (inout WindowCatalog) -> Void) {
        change(&catalog)
        if let id = focusedID, catalog.window(id) == nil { focusedID = nil }
        onChange?()
    }

    private func noteFocus(_ id: WindowID, pid: pid_t) {
        guard pid == frontmostPID, pendingActivation == nil || pendingActivation == id else { return }
        focusedID = id
        catalog.touch(id)
    }

    // MARK: Scanning

    private func candidates(onScreenOwners: Set<pid_t>) -> [NSRunningApplication] {
        NSWorkspace.shared.runningApplications.filter { app in
            let pid = app.processIdentifier
            // Asking our own process through Accessibility off the main thread is unsafe.
            guard pid > 0, pid != ProcessInfo.processInfo.processIdentifier, !app.isTerminated else { return false }
            if app.bundleIdentifier.map(WindowFilterEngine.systemBundleIDs.contains) == true { return false }
            // Only Dock-visible (.regular) apps belong in the switcher; keep rescanning
            // non-regular pids only if they still have stale entries in the catalog.
            return app.activationPolicy == .regular || !catalog.refs(pid: pid).isEmpty
        }
    }

    func rescan(_ pid: pid_t) {
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        scan(app)
    }

    private func scan(_ app: NSRunningApplication, completion: @escaping () -> Void = {}) {
        let pid = app.processIdentifier
        guard isRunning, pid != ProcessInfo.processInfo.processIdentifier else { return completion() }
        guard scansInFlight.insert(pid).inserted else {
            rescanWaiters[pid, default: []].append(completion)
            return
        }
        scanWaiters[pid, default: []].append(completion)
        tracker.observe(pid)

        let descriptor = AppDescriptor(
            pid: pid, bundleID: app.bundleIdentifier, name: app.localizedName ?? "Unknown",
            isRegular: app.activationPolicy == .regular, isHidden: app.isHidden
        )
        let known = catalog.refs(pid: pid)
        let epoch = catalog.spaceEpoch
        workers.addOperation { [weak self] in
            let result = WindowScanner.scan(descriptor, known: known, epoch: epoch)
            DispatchQueue.main.async { self?.finish(result, app: app) }
        }
    }

    private func finish(_ scan: AppScan, app: NSRunningApplication) {
        let pid = scan.app.pid
        scansInFlight.remove(pid)
        let waiters = scanWaiters.removeValue(forKey: pid) ?? []

        if isRunning, !app.isTerminated {
            var new: [WindowRef] = []
            mutate { new = $0.apply(scan) }
            if !new.isEmpty { tracker.watchDestruction(of: new, pid: pid) }
            if scan.isComplete, pid == frontmostPID {
                if let id = scan.focused.flatMap(catalog.id(for:)) {
                    noteFocus(id, pid: pid)
                } else if pendingActivation == nil {
                    focusedID = nil
                }
            }
        }
        waiters.forEach { $0() }

        if let next = rescanWaiters.removeValue(forKey: pid) {
            self.scan(app) { next.forEach { $0() } }
        }
    }

    /// There is no usage history at launch. Window stacking is the best available first guess;
    /// after this, only real focus events count.
    private func seedRecency() {
        workers.addOperation { [weak self] in
            let stacking = OnScreenWindow.current()
            DispatchQueue.main.async {
                guard let self else { return }
                let windows = self.catalog.windows
                let ids = stacking.compactMap { item in
                    windows.first { $0.app.pid == item.pid && $0.frame == item.bounds }?.id
                }
                self.catalog.seedRecency(ids)
            }
        }
    }
}
