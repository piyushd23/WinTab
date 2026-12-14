import Foundation

/// Supplies the switching engine with windows. Implemented by `WindowDiscoveryService`.
@MainActor
protocol WindowProviding: AnyObject {
    /// Eligible windows in display order.
    var eligibleWindows: [WindowInfo] { get }
    /// The window that has focus now, if it can be determined.
    var currentWindowID: WindowID? { get }
    /// Whether at least one full discovery pass has finished.
    var isReady: Bool { get }

    func refresh(completion: @escaping @MainActor () -> Void)
}

enum ActivationResult: Equatable, Sendable {
    case activated
    /// The requests were accepted, but focus could not be confirmed in time.
    case unconfirmed
    case windowGone
    case appNotResponding
    /// A newer activation replaced this one.
    case superseded
}

@MainActor
protocol WindowActivating: AnyObject {
    func activate(_ id: WindowID, completion: @escaping @MainActor (ActivationResult) -> Void)
    /// Asks the window's app to quit. Returns false if it cannot be asked.
    func quitApp(of id: WindowID) -> Bool
    /// Presses the window's close button.
    func close(_ id: WindowID, completion: @escaping @MainActor (Bool) -> Void)
}
