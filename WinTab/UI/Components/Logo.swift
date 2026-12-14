import AppKit

/// The WinTab mark: two outlined windows in slight perspective, one in front of the other.
/// Also compiled into scripts/make-icon, so the app icon and menu-bar icon share one drawing.
enum Logo {
    /// The mark is designed on an 18-point square, the size of a menu-bar icon.
    static let designSize: CGFloat = 18

    private static let lineWidth: CGFloat = 1.5
    private static let gap: CGFloat = 0.9
    private static let back = outline(CGRect(x: 1.2, y: 4.9, width: 11.75, height: 8.4))
    private static let front = outline(CGRect(x: 4.9, y: 2.4, width: 11.95, height: 8.3))

    /// Each window is filled with a gradient running from its top-left to its bottom-right colour.
    static func draw(in rect: NSRect, front frontColors: [NSColor], back backColors: [NSColor]) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.minX, y: rect.minY)
        context.scaleBy(x: rect.width / designSize, y: rect.height / designSize)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        defer { context.endTransparencyLayer() }

        stroke(back, backColors, in: context)
        // Cut the back window away where the front one covers it, plus a small gap.
        context.saveGState()
        context.setBlendMode(.clear)
        context.setLineWidth(lineWidth + gap * 2)
        context.setLineJoin(.round)
        context.addPath(front)
        context.drawPath(using: .fillStroke)
        context.restoreGState()
        stroke(front, frontColors, in: context)
    }

    /// Black with transparency; macOS tints it for light, dark and highlighted menu bars.
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: designSize, height: designSize), flipped: false) { rect in
            draw(in: rect, front: [.black, .black], back: [.black, .black])
            return true
        }
        image.isTemplate = true
        return image
    }

    /// A rounded rectangle whose top and bottom edges climb to the right.
    private static func outline(_ rect: CGRect) -> CGPath {
        let slope: CGFloat = 0.184
        var shear = CGAffineTransform(a: 1, b: slope, c: 0, d: 1, tx: 0, ty: -slope * rect.minX)
        return CGPath(roundedRect: rect, cornerWidth: 1.25, cornerHeight: 1.25, transform: &shear)
    }

    private static func stroke(_ path: CGPath, _ colors: [NSColor], in context: CGContext) {
        context.saveGState()
        context.addPath(path)
        context.setLineWidth(lineWidth)
        context.replacePathWithStrokedPath()
        context.clip()
        let bounds = path.boundingBox.insetBy(dx: -lineWidth, dy: -lineWidth)
        if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: nil) {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: bounds.minX, y: bounds.maxY), end: CGPoint(x: bounds.maxX, y: bounds.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        context.restoreGState()
    }
}
