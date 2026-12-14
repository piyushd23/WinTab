import CoreGraphics
import Foundation

/// Interprets the pointer while the switcher is open: what to highlight, and when something being
/// dragged has rested on a card long enough to bring that window forward.
struct PointerTracker {
    struct Outcome: Equatable {
        /// The card under the pointer.
        var hovered: WindowID?
        /// Whether the user is carrying something from another app.
        var isDragging = false
        /// The window to bring forward now.
        var springs: WindowID?
    }

    /// Finder's spring-loaded folders use a similar delay.
    static let springDelay: TimeInterval = 0.5

    private let start: CGPoint
    private var hasMoved = false
    private var wasDown: Bool
    private var isDragging: Bool
    private var resting: (id: WindowID, since: TimeInterval)?

    /// A button already held when the switcher opens means a drag is under way.
    init(location: CGPoint, isButtonDown: Bool) {
        start = location
        wasDown = isButtonDown
        isDragging = isButtonDown
    }

    mutating func update(
        location: CGPoint, isButtonDown: Bool, isInsidePanel: Bool, card: WindowID?, now: TimeInterval
    ) -> Outcome {
        // The switcher may open right under the pointer. That alone means nothing.
        if hypot(location.x - start.x, location.y - start.y) > 3 { hasMoved = true }
        // Pressing on the panel is a click; pressing elsewhere can start a drag.
        if isButtonDown, !wasDown { isDragging = !isInsidePanel }
        if !isButtonDown { isDragging = false }
        wasDown = isButtonDown

        guard hasMoved, let card else {
            resting = nil
            return Outcome(isDragging: isDragging)
        }
        guard isDragging else {
            resting = nil
            return Outcome(hovered: card)
        }
        guard let current = resting, current.id == card else {
            resting = (card, now)
            return Outcome(hovered: card, isDragging: true)
        }
        return Outcome(hovered: card, isDragging: true, springs: now - current.since >= Self.springDelay ? card : nil)
    }
}
