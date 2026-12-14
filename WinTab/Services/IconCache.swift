import AppKit

/// App icons, rendered once at the largest size the switcher uses. Full icons carry every
/// representation up to 1024 px and would dominate memory.
@MainActor
final class IconCache {
    static let shared = IconCache()

    private let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 80
        return cache
    }()
    private let pointSize: CGFloat = 80

    func icon(for app: AppDescriptor) -> NSImage {
        icon(key: app.bundleID ?? "pid:\(app.pid)") {
            NSRunningApplication(processIdentifier: app.pid)?.icon
        }
    }

    func icon(bundleID: String) -> NSImage {
        icon(key: bundleID) {
            NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
                .map { NSWorkspace.shared.icon(forFile: $0.path) }
        }
    }

    private func icon(key: String, load: () -> NSImage?) -> NSImage {
        if let cached = cache.object(forKey: key as NSString) { return cached }
        guard let source = load() else { return NSWorkspace.shared.icon(for: .applicationBundle) }
        let icon = render(source)
        cache.setObject(icon, forKey: key as NSString)
        return icon
    }

    private func render(_ source: NSImage) -> NSImage {
        let pixels = Int(pointSize * 2)
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ) else { return source }
        bitmap.size = NSSize(width: pointSize, height: pointSize)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        source.draw(in: NSRect(origin: .zero, size: bitmap.size))
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: bitmap.size)
        image.addRepresentation(bitmap)
        return image
    }
}
