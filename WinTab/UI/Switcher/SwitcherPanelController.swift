import AppKit
import Combine
import SwiftUI

/// Shows the engine's session in a floating panel that never takes focus.
@MainActor
final class SwitcherPanelController {
    /// Quick taps finish within this time and switch without flashing the overlay.
    private static let showDelay: TimeInterval = 0.05

    private let engine: SwitcherEngine
    private let preferences: () -> Preferences
    private let previews: WindowPreviewService
    private let model: SwitcherViewModel
    private lazy var panel = makePanel()
    private var subscription: AnyCancellable?
    private var pendingShow: DispatchWorkItem?
    private var invocation: Metrics.Interval?
    private var pointer: PointerTracker?
    private var pointerTimer: Timer?
    /// Chosen once per session, so the overlay does not jump between displays.
    private var screen: NSScreen?

    init(engine: SwitcherEngine, previews: WindowPreviewService, preferences: @escaping () -> Preferences) {
        self.engine = engine
        self.previews = previews
        model = SwitcherViewModel()
        self.preferences = preferences
        model.onChoose = { [weak engine] in engine?.choose($0) }
        subscription = engine.$session.sink { [weak self] session in
            if let session { self?.update(session) } else { self?.hide() }
        }
    }

    private func update(_ session: SwitcherSession) {
        let preferences = preferences()
        let screen = self.screen ?? targetScreen(preferences.placement)
        self.screen = screen

        let area = screen.visibleFrame
        let layout = SwitcherLayout(windows: session.windows, options: .init(preferences), available: area.size)
        engine.cardFrames = layout.cardFrames
        let content = SwitcherViewModel.Content(
            windows: session.windows, selectedID: session.selectedID, closingIDs: session.closingIDs, layout: layout
        )
        let hasNewWindows = model.content.map { Set($0.windows.map(\.id)) != Set(content.windows.map(\.id)) } ?? false
        if model.content != content { model.content = content }
        if hasNewWindows, panel.isVisible { capturePreviews() }

        let size = layout.panelSize
        let frame = NSRect(
            x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
            width: size.width, height: size.height
        )
        if panel.frame != frame { panel.setFrame(frame, display: false) }

        guard !panel.isVisible, pendingShow == nil else { return }
        invocation = Metrics.begin("invocation")
        let show = DispatchWorkItem { [weak self] in self?.show() }
        pendingShow = show
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.showDelay, execute: show)
    }

    private func show() {
        pendingShow = nil
        let fades = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.alphaValue = fades ? 0 : 1
        panel.orderFrontRegardless()
        if fades {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.1
                panel.animator().alphaValue = 1
            }
        }
        panel.displayIfNeeded()
        panel.invalidateShadow()
        if let invocation { Metrics.end(invocation) }
        invocation = nil
        // Only now, so that quick taps never capture anything.
        capturePreviews()
        startFollowingPointer()
    }

    /// Reads the pointer position while the overlay is up. During a drag macOS sends mouse events
    /// only to the app the drag came from, so there is nothing to subscribe to.
    private func startFollowingPointer() {
        pointer = PointerTracker(location: NSEvent.mouseLocation, isButtonDown: Self.isButtonDown)
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followPointer() }
        }
        RunLoop.main.add(timer, forMode: .common)
        pointerTimer = timer
    }

    private static var isButtonDown: Bool { NSEvent.pressedMouseButtons & 1 != 0 }

    private func followPointer() {
        guard let content = model.content else { return }
        let location = NSEvent.mouseLocation
        let isInside = panel.frame.contains(location)
        let point = CGPoint(
            x: location.x - panel.frame.minX - model.cardsOrigin.x,
            y: panel.frame.maxY - location.y - model.cardsOrigin.y
        )
        let card = isInside ? content.layout.card(at: point).map { content.windows[$0].id } : nil
        guard let outcome = pointer?.update(
            location: location, isButtonDown: Self.isButtonDown, isInsidePanel: isInside, card: card,
            now: ProcessInfo.processInfo.systemUptime
        ) else { return }

        if model.hoveredID != outcome.hovered { model.hoveredID = outcome.hovered }
        // While dragging, the card under the pointer is the selection, so letting go of the
        // modifier goes there too.
        if outcome.isDragging, let id = outcome.hovered { engine.select(id) }
        if let id = outcome.springs, !content.closingIDs.contains(id) { engine.choose(id) }
    }

    private func capturePreviews() {
        guard let content = model.content, let size = content.layout.cardSizes.first,
              content.layout.options.style == .previews else { return previews.discardAll() }
        let scale = screen?.backingScaleFactor ?? 2
        let height = size.height * scale
        // The selected window first: it is the one being looked at.
        let windows = content.windows.filter { $0.id == content.selectedID }
            + content.windows.filter { $0.id != content.selectedID }
        previews.capture(windows, fitting: CGSize(width: height * SwitcherLayout.previewAspects.upperBound, height: height))
    }

    private func hide() {
        pendingShow?.cancel()
        pendingShow = nil
        invocation = nil
        screen = nil
        pointerTimer?.invalidate()
        pointerTimer = nil
        pointer = nil
        model.hoveredID = nil
        previews.stop()
        if panel.isVisible { panel.orderOut(nil) }
        // Let go of the cards, so an idle app holds no titles or views.
        model.content = nil
    }

    private func targetScreen(_ placement: DisplayPlacement) -> NSScreen {
        let fallback = NSScreen.main ?? NSScreen.screens[0]
        switch placement {
        case .activeWindow:
            // NSScreen.main follows the display that has keyboard focus, whichever app owns it.
            return fallback
        case .pointer:
            return NSScreen.screens.first { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) } ?? fallback
        case .primary:
            return NSScreen.screens[0]
        }
    }

    private func makePanel() -> NSPanel {
        let panel = OverlayPanel(
            contentRect: NSRect(origin: .zero, size: SwitcherLayout.emptySize),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        panel.level = .popUpMenu
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.setAccessibilityLabel("Window switcher")

        let host = ClickThroughHostingView(rootView: SwitcherView(model: model, previews: previews))
        host.sizingOptions = []
        host.autoresizingMask = [.width, .height]
        panel.contentView = Self.background(containing: host)
        return panel
    }

    /// Liquid Glass where macOS has it, the classic translucent material elsewhere.
    private static func background(containing content: NSView) -> NSView {
        if #available(macOS 26, *) {
            let glass = NSGlassEffectView()
            glass.cornerRadius = SwitcherLayout.cornerRadius
            glass.contentView = content
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .popover
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.maskImage = .roundedMask(radius: SwitcherLayout.cornerRadius)
        content.frame = effect.bounds
        effect.addSubview(content)
        return effect
    }
}

private final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Accepts clicks although the panel is never the key window.
private final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private extension NSImage {
    /// A stretchable rounded rectangle; masking this way also shapes the window's shadow.
    static func roundedMask(radius: CGFloat) -> NSImage {
        let edge = radius * 2 + 1
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
