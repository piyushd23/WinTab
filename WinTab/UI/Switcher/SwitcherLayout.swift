import CoreGraphics
import Foundation

/// Sizes and rows of the overlay, computed from settings and the available screen area.
struct SwitcherLayout: Equatable {
    struct Options: Equatable {
        var style = SwitcherLayoutStyle.previews
        var size = SwitcherSize.medium
        var density = SwitcherDensity.comfortable
        var showsNames = true
        var showsTitles = true

        init() {}

        init(_ preferences: Preferences) {
            style = preferences.style
            size = preferences.size
            density = preferences.density
            showsNames = preferences.showsAppNames
            showsTitles = preferences.showsWindowTitles
        }
    }

    let options: Options
    let cardSizes: [CGSize]
    /// Indices of the cards in each row, top to bottom.
    let rows: [Range<Int>]
    /// Where each card sits, for moving the selection up and down.
    let cardFrames: [CGRect]
    let iconSize: CGFloat
    let titleSize: CGFloat
    let nameSize: CGFloat
    let cardPadding: CGFloat
    /// Height of the icon-and-title strip above a preview.
    let headerHeight: CGFloat
    let spacing: CGFloat
    let inset: CGFloat
    /// Size of the whole panel.
    let panelSize: CGSize
    let scrolls: Bool

    static let cornerRadius: CGFloat = 26
    static let emptySize = CGSize(width: 260, height: 96)
    /// Previews narrower or wider than this are letterboxed, so every title stays readable.
    static let previewAspects: ClosedRange<CGFloat> = 0.85...1.9

    init(windows: [WindowInfo], options: Options, available: CGSize) {
        self.init(aspects: windows.map { window in
            guard let size = window.frame?.size, size.width > 0, size.height > 0 else { return 1.5 }
            return size.width / size.height
        }, options: options, available: available)
    }

    /// - Parameter aspects: width divided by height of each window.
    init(aspects: [CGFloat], options: Options, available: CGSize) {
        self.options = options
        let scale: CGFloat = [.small: 0.82, .medium: 1, .large: 1.28][options.size]!
        let isCompact = options.density == .compact
        let isPreview = options.style == .previews
        let spacing: CGFloat = isPreview ? (isCompact ? 4 : 10) : (isCompact ? 2 : 6)
        let inset: CGFloat = isPreview ? (isCompact ? 10 : 20) : (isCompact ? 8 : 14)
        // Around a preview this is the gap between the card and its selection outline.
        let cardPadding = isPreview ? 7 : ((isCompact ? 6 : 10) * scale).rounded()
        titleSize = (13 * scale).rounded()
        nameSize = (11 * scale).rounded()
        let headerHeight = (34 * scale).rounded()
        self.spacing = spacing
        self.inset = inset
        self.cardPadding = cardPadding
        self.headerHeight = headerHeight

        let titleLine = (titleSize * 1.3).rounded(.up)
        let nameLine = (nameSize * 1.3).rounded(.up)
        let maximum = CGSize(width: available.width * 0.86 - inset * 2, height: available.height * 0.8 - inset * 2)
        let count = aspects.count
        func height(of rows: [Range<Int>], _ sizes: [CGSize]) -> CGFloat {
            rows.reduce(0) { $0 + sizes[$1.lowerBound].height } + CGFloat(max(0, rows.count - 1)) * spacing
        }

        var sizes: [CGSize]
        var rows: [Range<Int>]
        switch options.style {
        case .previews:
            iconSize = (18 * scale).rounded()
            // Like Windows, shrink the previews before resorting to scrolling.
            (sizes, rows) = ([], [])
            for shrink: CGFloat in [1, 0.85, 0.7, 0.55] {
                let previewHeight = (150 * scale * shrink).rounded()
                sizes = aspects.map { aspect in
                    let width = min(max(aspect, Self.previewAspects.lowerBound), Self.previewAspects.upperBound) * previewHeight
                    return CGSize(
                        width: min(width.rounded() + cardPadding * 2, maximum.width),
                        height: previewHeight + headerHeight + cardPadding * 2
                    )
                }
                rows = Self.wrap(sizes, within: maximum.width, spacing: spacing)
                if height(of: rows, sizes) <= maximum.height { break }
            }
        case .grid:
            iconSize = (36 * scale).rounded()
            let text = (options.showsTitles ? titleLine : 0) + (options.showsNames ? nameLine : 0)
            let card = CGSize(width: (268 * scale).rounded(), height: max(iconSize, text) + cardPadding * 2)
            func fitting(_ limit: CGFloat, _ item: CGFloat) -> Int { max(1, Int((limit + spacing) / (item + spacing))) }
            // Prefer a compact block over one long row: scanning is quicker in two directions.
            let balanced = Int((Double(count) * 1.2).squareRoot().rounded(.up))
            let needed = Int((Double(count) / Double(fitting(maximum.height, card.height))).rounded(.up))
            let columns = max(1, min(fitting(maximum.width, card.width), max(balanced, needed), count))
            sizes = Array(repeating: card, count: count)
            rows = stride(from: 0, to: count, by: columns).map { $0..<min($0 + columns, count) }
        case .horizontal:
            iconSize = (64 * scale).rounded()
            let text = (options.showsTitles ? titleLine * 2 : 0) + (options.showsNames ? nameLine : 0)
            let hasText = options.showsTitles || options.showsNames
            let card = CGSize(
                width: hasText ? (124 * scale).rounded() : iconSize + cardPadding * 2,
                height: iconSize + (hasText ? text + 6 : 0) + cardPadding * 2
            )
            sizes = Array(repeating: card, count: count)
            rows = count > 0 ? [0..<count] : []
        }
        cardSizes = sizes
        self.rows = rows

        guard count > 0 else {
            cardFrames = []
            panelSize = Self.emptySize
            scrolls = false
            return
        }

        func width(of row: Range<Int>) -> CGFloat {
            row.reduce(0) { $0 + sizes[$1].width } + CGFloat(row.count - 1) * spacing
        }
        let content = CGSize(width: rows.map(width).max() ?? 0, height: height(of: rows, sizes))
        var frames: [CGRect] = []
        var y: CGFloat = 0
        for row in rows {
            var x = isPreview ? (content.width - width(of: row)) / 2 : 0
            for index in row {
                frames.append(CGRect(origin: CGPoint(x: x, y: y), size: sizes[index]))
                x += sizes[index].width + spacing
            }
            y += sizes[row.lowerBound].height + spacing
        }
        cardFrames = frames
        scrolls = content.width > maximum.width || content.height > maximum.height
        panelSize = CGSize(
            width: min(content.width, maximum.width) + inset * 2,
            height: min(content.height, maximum.height) + inset * 2
        )
    }

    /// The card at a point measured from the top-left corner of the first row's area.
    func card(at point: CGPoint) -> Int? {
        cardFrames.firstIndex { $0.contains(point) }
    }

    private static func wrap(_ sizes: [CGSize], within limit: CGFloat, spacing: CGFloat) -> [Range<Int>] {
        var rows: [Range<Int>] = []
        var start = 0
        var width: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            if index > start, width + spacing + size.width > limit {
                rows.append(start..<index)
                start = index
                width = 0
            }
            width += (index > start ? spacing : 0) + size.width
        }
        if start < sizes.count { rows.append(start..<sizes.count) }
        return rows
    }
}
