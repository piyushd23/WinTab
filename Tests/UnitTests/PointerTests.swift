import CoreGraphics
import Testing
@testable import WinTab

@Suite struct PointerTrackerTests {
    let a = WindowID(rawValue: 1), b = WindowID(rawValue: 2)

    private func update(
        _ tracker: inout PointerTracker, x: CGFloat, down: Bool, card: WindowID?, at time: Double
    ) -> PointerTracker.Outcome {
        tracker.update(
            location: CGPoint(x: x, y: 0), isButtonDown: down, isInsidePanel: card != nil, card: card, now: time
        )
    }

    @Test func hoverHighlightsOnlyAfterThePointerMoves() {
        var tracker = PointerTracker(location: .zero, isButtonDown: false)
        #expect(update(&tracker, x: 0, down: false, card: a, at: 0).hovered == nil)
        #expect(update(&tracker, x: 10, down: false, card: a, at: 1) == .init(hovered: a))
        #expect(update(&tracker, x: 10, down: false, card: a, at: 9).springs == nil, "hovering never switches")
        #expect(update(&tracker, x: 20, down: false, card: nil, at: 10).hovered == nil)
    }

    @Test func restingADragOnACardSpringsIt() {
        var tracker = PointerTracker(location: .zero, isButtonDown: true)
        #expect(update(&tracker, x: 10, down: true, card: a, at: 0) == .init(hovered: a, isDragging: true))
        #expect(update(&tracker, x: 12, down: true, card: a, at: 0.4).springs == nil)
        #expect(update(&tracker, x: 14, down: true, card: a, at: 0.5).springs == a)
    }

    @Test func movingToAnotherCardStartsOver() {
        var tracker = PointerTracker(location: .zero, isButtonDown: true)
        _ = update(&tracker, x: 10, down: true, card: a, at: 0)
        #expect(update(&tracker, x: 90, down: true, card: b, at: 0.6).springs == nil)
        #expect(update(&tracker, x: 90, down: true, card: b, at: 1.1).springs == b)
    }

    @Test func switcherOpeningUnderADragDoesNotSpring() {
        var tracker = PointerTracker(location: .zero, isButtonDown: true)
        #expect(update(&tracker, x: 0, down: true, card: a, at: 5) == .init(isDragging: true))
        #expect(update(&tracker, x: 0, down: true, card: a, at: 9).springs == nil)
    }

    @Test func pressingOnACardIsAClickNotADrag() {
        var tracker = PointerTracker(location: .zero, isButtonDown: false)
        _ = update(&tracker, x: 10, down: false, card: a, at: 0)
        #expect(!update(&tracker, x: 10, down: true, card: a, at: 1).isDragging)
        #expect(update(&tracker, x: 10, down: true, card: a, at: 3).springs == nil)
    }

    @Test func droppingEndsTheDrag() {
        var tracker = PointerTracker(location: .zero, isButtonDown: true)
        _ = update(&tracker, x: 10, down: true, card: a, at: 0)
        #expect(update(&tracker, x: 10, down: false, card: a, at: 2) == .init(hovered: a))
    }

    @Test func pointsMapToCards() {
        let layout = SwitcherLayout(aspects: [1.5, 1.5], options: .init(), available: CGSize(width: 1600, height: 900))
        for (index, frame) in layout.cardFrames.enumerated() {
            #expect(layout.card(at: CGPoint(x: frame.midX, y: frame.midY)) == index)
        }
        #expect(layout.card(at: CGPoint(x: -5, y: 5)) == nil)
    }
}
