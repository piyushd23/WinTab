import SwiftUI

/// What the overlay currently shows. Filled in by `SwitcherPanelController`.
@MainActor
final class SwitcherViewModel: ObservableObject {
    struct Content: Equatable {
        var windows: [WindowInfo]
        var selectedID: WindowID?
        var closingIDs: Set<WindowID> = []
        var layout: SwitcherLayout
    }

    @Published var content: Content?
    @Published var hoveredID: WindowID?
    /// Top-left corner of the cards within the panel; changes when scrolling.
    var cardsOrigin = CGPoint.zero
    var onChoose: ((WindowID) -> Void)?
}

struct SwitcherView: View {
    @ObservedObject var model: SwitcherViewModel
    @ObservedObject var previews: WindowPreviewService
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        if let content = model.content {
            if content.windows.isEmpty {
                Text("No open windows")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                cards(content)
            }
        }
    }

    private func cards(_ content: SwitcherViewModel.Content) -> some View {
        let layout = content.layout
        let isRow = layout.options.style == .horizontal
        return ScrollViewReader { proxy in
            ScrollView(layout.scrolls ? (isRow ? .horizontal : .vertical) : [], showsIndicators: false) {
                VStack(alignment: layout.options.style == .previews ? .center : .leading, spacing: layout.spacing) {
                    ForEach(layout.rows, id: \.lowerBound) { row in
                        HStack(spacing: layout.spacing) {
                            ForEach(content.windows[row]) { window in card(window, content) }
                        }
                    }
                }
                .background {
                    GeometryReader { geometry in
                        let origin = geometry.frame(in: .global).origin
                        Color.clear
                            .onAppear { model.cardsOrigin = origin }
                            .onChange(of: origin) { model.cardsOrigin = $0 }
                    }
                }
                .padding(layout.inset)
                .frame(minWidth: layout.panelSize.width)
                // The highlight glides between cards instead of jumping.
                .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.86), value: content.selectedID)
            }
            .onAppear { scroll(proxy, content) }
            .onChange(of: content.selectedID) { _ in scroll(proxy, content) }
        }
    }

    private func card(_ window: WindowInfo, _ content: SwitcherViewModel.Content) -> some View {
        let index = content.windows.firstIndex { $0.id == window.id } ?? 0
        return WindowCard(
            window: window, isSelected: window.id == content.selectedID,
            isHovered: window.id == model.hoveredID, layout: content.layout,
            size: content.layout.cardSizes[index], preview: previews.images[window.id],
            highlight: selection
        )
        .opacity(content.closingIDs.contains(window.id) ? 0.35 : 1)
        .id(window.id)
        .onTapGesture { model.onChoose?(window.id) }
    }

    private func scroll(_ proxy: ScrollViewProxy, _ content: SwitcherViewModel.Content) {
        guard content.layout.scrolls, let id = model.content?.selectedID else { return }
        proxy.scrollTo(id)
    }
}

private struct WindowCard: View {
    let window: WindowInfo
    let isSelected: Bool
    let isHovered: Bool
    let layout: SwitcherLayout
    let size: CGSize
    let preview: CGImage?
    let highlight: Namespace.ID

    private var options: SwitcherLayout.Options { layout.options }
    private var isDimmed: Bool { window.isMinimized || window.app.isHidden }

    var body: some View {
        Group {
            switch options.style {
            case .previews: previewCard
            case .grid: row
            case .horizontal: tile
            }
        }
        .padding(layout.cardPadding)
        .frame(width: size.width, height: size.height)
        .background {
            if isSelected {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                Group {
                    if options.style == .previews {
                        shape.fill(accent.opacity(0.18)).overlay { shape.strokeBorder(accent, lineWidth: 3) }
                    } else {
                        shape.fill(accent)
                    }
                }
                .matchedGeometryEffect(id: "highlight", in: highlight)
            } else if isHovered {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color.primary.opacity(0.1))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    /// The Windows look: icon and title above a picture of the window.
    private var previewCard: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                icon
                Text(previewTitle)
                    .font(.system(size: layout.titleSize, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
                stateSymbol
            }
            .padding(.horizontal, 6)
            .frame(height: layout.headerHeight - 4)
            .padding(.bottom, 4)

            ZStack {
                Color.primary.opacity(0.07)
                if let preview {
                    Image(decorative: preview, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .opacity(isDimmed ? 0.6 : 1)
                } else {
                    Image(nsImage: IconCache.shared.icon(for: window.app))
                        .resizable()
                        .frame(width: 64, height: 64)
                        .opacity(isDimmed ? 0.55 : 1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5)
            }
            .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
        }
    }

    private var previewTitle: String {
        guard options.showsTitles else { return window.app.name }
        let title = window.displayTitle
        // Many titles already end with the app's name.
        guard options.showsNames, !title.localizedCaseInsensitiveContains(window.app.name) else { return title }
        return "\(title) – \(window.app.name)"
    }

    private var row: some View {
        HStack(spacing: layout.cardPadding) {
            icon
            VStack(alignment: .leading, spacing: 0) {
                if options.showsTitles { title.lineLimit(1) }
                if options.showsNames { name }
            }
            Spacer(minLength: 0)
            stateSymbol
        }
    }

    private var tile: some View {
        VStack(spacing: 0) {
            icon.overlay(alignment: .bottomTrailing) {
                if isDimmed {
                    stateSymbol
                        .frame(width: layout.iconSize * 0.34, height: layout.iconSize * 0.34)
                        .background(.regularMaterial, in: Circle())
                }
            }
            if options.showsTitles || options.showsNames {
                VStack(spacing: 0) {
                    if options.showsTitles { title.lineLimit(2).multilineTextAlignment(.center) }
                    if options.showsNames { name }
                    Spacer(minLength: 0)
                }
                .padding(.top, 6)
            }
        }
    }

    private var icon: some View {
        Image(nsImage: IconCache.shared.icon(for: window.app))
            .resizable()
            .frame(width: layout.iconSize, height: layout.iconSize)
            .opacity(isDimmed ? 0.55 : 1)
    }

    private var title: some View {
        Text(window.displayTitle)
            .font(.system(size: layout.titleSize, weight: .medium))
            .truncationMode(.middle)
            .foregroundStyle(isSelected ? AnyShapeStyle(selectedText) : AnyShapeStyle(.primary))
    }

    private var name: some View {
        Text(window.app.name)
            .font(.system(size: layout.nameSize))
            .lineLimit(1)
            .foregroundStyle(isSelected ? AnyShapeStyle(selectedText.opacity(0.85)) : AnyShapeStyle(.secondary))
    }

    @ViewBuilder
    private var stateSymbol: some View {
        if isDimmed {
            Image(systemName: window.isMinimized ? "minus" : "eye.slash")
                .font(.system(size: layout.nameSize, weight: .semibold))
                .foregroundStyle(
                    isSelected && options.style == .grid ? AnyShapeStyle(selectedText) : AnyShapeStyle(.secondary)
                )
        }
    }

    private var accent: Color { Color(nsColor: .controlAccentColor) }
    private var selectedText: Color { Color(nsColor: .alternateSelectedControlTextColor) }

    private var accessibilityLabel: String {
        var parts = [window.displayTitle, window.app.name]
        if window.isMinimized { parts.append("minimized") }
        if window.app.isHidden { parts.append("hidden") }
        return parts.joined(separator: ", ")
    }
}
