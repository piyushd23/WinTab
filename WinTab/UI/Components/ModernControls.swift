import SwiftUI

/// A shortcut drawn as separate key caps.
struct KeyCaps: View {
    let shortcut: Shortcut
    var size: CGFloat = 12

    private var keys: [String] {
        ModifierSet.ordered.filter { shortcut.modifiers.contains($0.modifier) }.map(\.symbol)
            + [Shortcut(keyCode: shortcut.keyCode).displayString]
    }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key)
                    .font(.system(size: size, weight: .medium, design: .rounded))
                    .padding(.horizontal, size * 0.55)
                    .frame(minWidth: size * 1.9, minHeight: size * 1.9)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: size * 0.5, style: .continuous))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcut.displayString)
    }
}

/// A rounded module, as in Control Center.
struct Tile<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// A white symbol on a coloured rounded square, as in System Settings.
struct SymbolBadge: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 22

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Chooses the switcher layout from miniature drawings of each.
struct LayoutChooser: View {
    @Binding var selection: SwitcherLayoutStyle
    var height: CGFloat = 46

    var body: some View {
        HStack(spacing: 8) {
            ForEach(SwitcherLayoutStyle.allCases) { style in
                let isSelected = style == selection
                Button { selection = style } label: {
                    VStack(spacing: 6) {
                        LayoutSketch(style: style, isSelected: isSelected)
                            .padding(8)
                            .frame(maxWidth: .infinity)
                            .frame(height: height)
                            .background(
                                isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.06),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                            )
                            .overlay {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
                            }
                        Text(style.shortTitle)
                            .font(.caption)
                            .foregroundStyle(isSelected ? .primary : .secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

private struct LayoutSketch: View {
    let style: SwitcherLayoutStyle
    let isSelected: Bool

    var body: some View {
        switch style {
        case .previews:
            HStack(spacing: 4) { ForEach(0..<3) { block($0, radius: 3) } }
        case .grid:
            VStack(spacing: 3) {
                ForEach(0..<3) { row in
                    HStack(spacing: 4) { ForEach(0..<2) { block(row * 2 + $0, radius: 2) } }
                }
            }
        case .horizontal:
            HStack(spacing: 5) {
                ForEach(0..<4) { block($0, radius: 4).frame(width: 13, height: 13) }
            }
        }
    }

    private func block(_ index: Int, radius: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(isSelected && index == 1 ? Color.accentColor : Color.primary.opacity(0.22))
    }
}

extension SwitcherLayoutStyle {
    var shortTitle: String {
        switch self {
        case .previews: return "Previews"
        case .grid: return "Titles"
        case .horizontal: return "Icons"
        }
    }
}
