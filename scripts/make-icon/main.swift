// Draws the app icon from the shared logo. Run through scripts/make-icon.sh.
import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

func color(_ hex: Int, alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
        blue: CGFloat(hex & 255) / 255, alpha: alpha
    )
}

func draw(scale: CGFloat) {
    // Apple's icon grid: an 824 pt shape on a 1024 pt canvas.
    let shape = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
    NSGradient(starting: color(0xFFE9D6), ending: color(0xFFFFFF))!.draw(in: shape, angle: 90)

    let glow = NSShadow()
    glow.shadowColor = color(0xFF6A00, alpha: 0.35)
    // Shadows ignore the canvas transform, so they are scaled by hand.
    glow.shadowBlurRadius = 44 * scale
    glow.shadowOffset = NSSize(width: 0, height: -16 * scale)
    glow.set()
    Logo.draw(
        in: NSRect(x: 202, y: 202, width: 620, height: 620),
        front: [color(0xFF9A0A), color(0xFF3D00)], back: [color(0xFFC933), color(0xFF8A00)]
    )
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        )!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let transform = NSAffineTransform()
        transform.scale(by: CGFloat(pixels) / 1024)
        transform.concat()
        draw(scale: CGFloat(pixels) / 1024)
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try bitmap.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent(name))
    }
}
