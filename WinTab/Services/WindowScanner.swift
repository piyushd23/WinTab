import ApplicationServices
import Foundation

/// Reads one application's windows through Accessibility. Stateless; runs on worker threads.
enum WindowScanner {
    private static let attributes = [
        kAXRoleAttribute, kAXSubroleAttribute, kAXTitleAttribute, kAXMinimizedAttribute,
        "AXFullScreen", kAXPositionAttribute, kAXSizeAttribute,
    ]

    /// - Parameter known: references from earlier scans, checked for life if no longer listed.
    static func scan(_ app: AppDescriptor, known: [WindowRef], epoch: Int) -> AppScan {
        var scan = AppScan(app: app, epoch: epoch)
        let element = AXElement.application(app.pid)

        let (windows, error) = element.elements(kAXWindowsAttribute)
        switch error {
        case .success, .noValue, .attributeUnsupported:
            break
        default:
            scan.isComplete = false
            return scan
        }

        // Some apps leave their focused or main window out of the list.
        let main = element.element(kAXMainWindowAttribute)
        let focused = element.element(kAXFocusedWindowAttribute)
        var seen = Set<AXElement>()
        for window in windows + [main, focused].compactMap({ $0 }) where seen.insert(window).inserted {
            if let discovered = read(window).window { scan.listed.append(discovered) }
        }
        // A focused sheet or panel stands for the window it belongs to.
        let windowRefs = Set(scan.listed.filter { $0.role == kAXWindowRole }.map(\.ref))
        scan.focused = [focused, main].compactMap { $0.map(WindowRef.init) }.first(where: windowRefs.contains)

        let listedRefs = Set(scan.listed.map(\.ref))
        for ref in known where !listedRefs.contains(ref) {
            guard let window = ref.axElement else { continue }
            switch read(window) {
            case (let discovered?, _): scan.unlisted.append(discovered)
            case (nil, .invalidUIElement): scan.dead.insert(ref)
            default: break
            }
        }
        scan.backgroundTabs = backgroundTabs(in: scan)
        return scan
    }

    private static func read(_ element: AXElement) -> (window: DiscoveredWindow?, error: AXError) {
        let (values, error) = element.values(attributes)
        guard error == .success, let role = values[0] as? String else {
            // Batch reads can report success for a destroyed element; ask again directly.
            return (nil, error == .success ? element.value(kAXRoleAttribute).error : error)
        }
        var window = DiscoveredWindow(ref: WindowRef(element))
        window.role = role
        window.subrole = values[1] as? String
        window.title = values[2] as? String ?? ""
        window.isMinimized = values[3] as? Bool ?? false
        window.isFullscreen = values[4] as? Bool ?? false
        window.frame = AXElement.rect(position: values[5], size: values[6])
        window.displayID = window.frame.flatMap(display(containing:))
        return (window, error)
    }

    /// Native tabs are separate windows that share one frame, of which only the front one is
    /// listed. Tab groups are only looked up when such a coincidence exists.
    private static func backgroundTabs(in scan: AppScan) -> Set<WindowRef> {
        var tabs = Set<WindowRef>()
        for hidden in scan.unlisted where !hidden.isMinimized {
            for front in scan.listed where front.frame != nil && front.frame == hidden.frame {
                guard let element = front.ref.axElement else { continue }
                let children = element.elements(kAXChildrenAttribute).elements
                if children.contains(where: { $0.string(kAXRoleAttribute) == kAXTabGroupRole }) {
                    tabs.insert(hidden.ref)
                }
            }
        }
        return tabs
    }

    private static func display(containing frame: CGRect) -> CGDirectDisplayID? {
        var display = CGDirectDisplayID()
        var count: UInt32 = 0
        let center = CGPoint(x: frame.midX, y: frame.midY)
        guard CGGetDisplaysWithPoint(center, 1, &display, &count) == .success, count > 0 else { return nil }
        return display
    }
}

/// Core Graphics' view of on-screen windows: owner, bounds and stacking, front to back.
/// Needs no permission because it never reads titles.
struct OnScreenWindow: Equatable {
    let pid: pid_t
    let bounds: CGRect

    static func current() -> [OnScreenWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return [] }
        return list.compactMap { entry in
            guard entry[kCGWindowLayer as String] as? Int == 0,
                  let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
                  let boundsValue = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsValue),
                  bounds.width >= WindowFilterEngine.minimumSize.width,
                  bounds.height >= WindowFilterEngine.minimumSize.height else { return nil }
            return OnScreenWindow(pid: pid, bounds: bounds)
        }
    }
}
