import CoreGraphics
import Foundation
@testable import WinTab

func makeApp(
    _ pid: pid_t = 100, bundleID: String? = "com.example.app", name: String = "Example",
    isRegular: Bool = true, isHidden: Bool = false
) -> AppDescriptor {
    AppDescriptor(pid: pid, bundleID: bundleID, name: name, isRegular: isRegular, isHidden: isHidden)
}

func makeWindow(
    _ id: UInt64, app: AppDescriptor = makeApp(), title: String = "Document", subrole: String? = "AXStandardWindow",
    size: CGSize = CGSize(width: 800, height: 600)
) -> WindowInfo {
    WindowInfo(
        id: WindowID(rawValue: id), app: app, title: title, role: "AXWindow", subrole: subrole,
        isMinimized: false, isFullscreen: false, frame: CGRect(origin: .zero, size: size)
    )
}

func found(_ ref: String, title: String = "Document", frame: CGRect = CGRect(x: 0, y: 0, width: 800, height: 600)) -> DiscoveredWindow {
    DiscoveredWindow(ref: WindowRef(ref), title: title, frame: frame)
}

@MainActor
final class FakeWindows: WindowProviding {
    var eligibleWindows: [WindowInfo] = []
    var currentWindowID: WindowID?
    var isReady = true
    private var completions: [@MainActor () -> Void] = []

    init(_ count: Int) {
        eligibleWindows = (0..<count).map { makeWindow(UInt64($0 + 1)) }
        currentWindowID = eligibleWindows.first?.id
    }

    func refresh(completion: @escaping @MainActor () -> Void) { completions.append(completion) }

    func finishRefresh() {
        let pending = completions
        completions = []
        pending.forEach { $0() }
    }
}

@MainActor
final class FakeActivator: WindowActivating {
    var activated: [UInt64] = []
    var result = ActivationResult.activated
    var quit: [UInt64] = []
    var closed: [UInt64] = []
    var canClose = true

    func quitApp(of id: WindowID) -> Bool {
        if canClose { quit.append(id.rawValue) }
        return canClose
    }

    func close(_ id: WindowID, completion: @escaping @MainActor (Bool) -> Void) {
        if canClose { closed.append(id.rawValue) }
        completion(canClose)
    }

    func activate(_ id: WindowID, completion: @escaping @MainActor (ActivationResult) -> Void) {
        activated.append(id.rawValue)
        completion(result)
    }
}
