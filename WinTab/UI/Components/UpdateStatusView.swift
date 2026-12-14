import SwiftUI

extension UpdateService {
    /// Whether the update deserves space in the menu-bar popover.
    var hasNews: Bool {
        switch status {
        case .available, .installing, .failed(_, .some): return true
        default: return false
        }
    }
}

/// The current version, whether a newer one exists, and the button to get it.
struct UpdateStatusView: View {
    @ObservedObject var updates: UpdateService

    var body: some View {
        HStack(spacing: 10) {
            if updates.hasNews { SymbolBadge(symbol: "arrow.down", color: .orange, size: 28) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail {
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if updates.availableRelease != nil {
                    Button("What’s new") { updates.openReleasePage() }.buttonStyle(.link).font(.subheadline)
                }
            }
            Spacer()
            action
        }
    }

    private var title: String {
        switch updates.status {
        case .available(let release), .failed(_, let release?): return "WinTab \(release.version) is available"
        case .installing(let release): return "Updating to \(release.version)…"
        default: return "WinTab \(AppInfo.shortVersion)"
        }
    }

    private var detail: String? {
        switch updates.status {
        case .idle, .checking: return nil
        case .upToDate: return "Up to date"
        case .available: return "You have \(AppInfo.shortVersion)."
        case .installing: return "WinTab reopens by itself."
        case .failed(let message, _): return message
        }
    }

    @ViewBuilder
    private var action: some View {
        switch updates.status {
        case .checking, .installing:
            ProgressView().controlSize(.small)
        case .available:
            Button("Update Now") { updates.install() }.buttonStyle(.borderedProminent)
        case .failed(_, .some):
            Button("Try Again") { updates.install() }
        case .idle, .upToDate, .failed(_, nil):
            Button("Check Now") { updates.check() }
        }
    }
}
