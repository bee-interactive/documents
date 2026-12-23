import DocCore
import SwiftUI

struct ColorButton: View {
    enum Kind: String {
        case text
        case highlight

        var label: String {
            self == .text ? String(localized: "Couleur du texte") : String(localized: "Surlignage")
        }

        var options: [TextColor] {
            self == .text ? Swatches.texts : Swatches.highlights
        }

        func name(of color: TextColor?) -> String {
            guard let color else {
                return self == .text ? String(localized: "Automatique") : String(localized: "Aucun")
            }
            return self == .text
                ? Swatches.name(of: color, among: Swatches.texts, names: Swatches.textNames)
                : Swatches.name(of: color, among: Swatches.highlights, names: Swatches.highlightNames)
        }
    }

    let kind: Kind
    let controller: DocumentController?
    let color: TextColor?
    @Environment(PopupCenter.self) private var popups
    @State private var anchor = CGRect.zero

    var body: some View {
        ToolButton(isActive: popups.isOpen(kind.rawValue), action: open) {
            VStack(spacing: 3) {
                glyph
                    .frame(height: 14)
                RoundedRectangle(cornerRadius: 1, style: .continuous)
                    .fill(barColor)
                    .frame(width: 13, height: 3)
            }
            .offset(y: 1)
        }
        .accessibilityLabel(kind.label)
        .accessibilityValue(kind.name(of: color))
        .readAnchor($anchor)
    }

    @ViewBuilder var glyph: some View {
        switch kind {
        case .text:
            Text("A")
                .font(.system(size: 12, weight: .regular))
        case .highlight:
            SymbolIcon(name: "highlighter", size: 12)
        }
    }

    var barColor: Color {
        switch kind {
        case .text: Color(Swatches.ink(color))
        case .highlight: Color(Swatches.bar(forHighlight: color))
        }
    }

    func open() {
        popups.toggle(kind.rawValue, anchor: anchor) {
            ColorPalette(kind: kind, selected: color) { choice in
                popups.dismiss()
                switch kind {
                case .text: controller?.setTextColor(choice)
                case .highlight: controller?.setHighlight(choice)
                }
            }
        }
    }
}

struct ColorPalette: View {
    let kind: ColorButton.Kind
    let selected: TextColor?
    let choose: (TextColor?) -> Void

    var options: [TextColor?] {
        [nil] + kind.options
    }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(26), spacing: 6), count: 4), spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                Swatch(kind: kind, color: option, isSelected: option == selected) {
                    choose(option)
                }
            }
        }
        .padding(10)
        .panelBackground()
    }
}

struct Swatch: View {
    let kind: ColorButton.Kind
    let color: TextColor?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(fill)
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color(Palette.swatchBorder), lineWidth: 0.5)
                if kind == .highlight, color == nil {
                    Path { path in
                        path.move(to: CGPoint(x: 6, y: 20))
                        path.addLine(to: CGPoint(x: 20, y: 6))
                    }
                    .stroke(Color(Palette.destructive), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }
                if kind == .text {
                    Text("A")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(Palette.windowBackground))
                }
            }
            .frame(width: 26, height: 26)
            .padding(2)
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(Palette.accent), lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(kind.name(of: color))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .frame(width: 26, height: 26)
    }

    var fill: Color {
        switch kind {
        case .text: Color(Swatches.ink(color))
        case .highlight: Color(color.map(Swatches.highlight) ?? Palette.windowBackground)
        }
    }
}
