import DocCore
import SwiftUI

extension BlockContent {
    var label: String {
        switch self {
        case let .text(block): block.kind.label
        case .table: String(localized: "Tableau")
        case .image: String(localized: "Image")
        case .divider: String(localized: "Séparateur")
        case .pageBreak: String(localized: "Saut de page")
        }
    }
}

extension TextKind {
    static let styles: [TextKind] = [.body, .title, .subtitle, .heading, .quote]
    static let lists: [TextKind] = [.bullet, .numbered, .checkbox]

    var label: String {
        switch self {
        case .title: String(localized: "Titre")
        case .subtitle: String(localized: "Sous-titre")
        case .heading: String(localized: "Intertitre")
        case .body: String(localized: "Corps")
        case .quote: String(localized: "Citation")
        case .bullet: String(localized: "Puces")
        case .numbered: String(localized: "Numéros")
        case .checkbox: String(localized: "Cases à cocher")
        }
    }

    var shortcut: String? {
        switch self {
        case .title: "⌥⌘1"
        case .subtitle: "⌥⌘2"
        case .heading: "⌥⌘3"
        case .body: "⌥⌘0"
        default: nil
        }
    }
}

struct StyleMenuButton: View {
    let controller: DocumentController?
    @Environment(PopupCenter.self) private var popups
    @State private var anchor = CGRect.zero
    @State private var isHovering = false

    var body: some View {
        let label = controller?.activeBlock.label ?? TextKind.body.label
        Button {
            popups.toggle("style", anchor: anchor) {
                Self.menu(controller: controller, popups: popups)
            }
        } label: {
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 13))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(Color(Palette.buttonInactive))
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isHovering || popups.isOpen("style") ? Color(Palette.buttonHover) : .clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .fixedSize()
        .accessibilityLabel("Style")
        .accessibilityValue(label)
        .onHover { isHovering = $0 }
        .readAnchor($anchor)
    }

    static func menu(controller: DocumentController?, popups: PopupCenter) -> some View {
        MenuPanel(width: 180) {
            ForEach(TextKind.styles, id: \.self) { kind in
                MenuRow(title: kind.label, shortcut: kind.shortcut, isChecked: controller?.activeKind == kind) {
                    popups.dismiss()
                    controller?.setKind(kind)
                }
            }
        }
    }
}

struct ListRows: View {
    let controller: DocumentController
    let popups: PopupCenter

    var body: some View {
        ForEach(TextKind.lists, id: \.self) { kind in
            MenuRow(title: kind.label, isChecked: controller.activeKind == kind) {
                popups.dismiss()
                controller.toggleList(kind)
            }
        }
        if controller.activeKind?.isList == true {
            MenuSeparator()
            MenuRow(title: String(localized: "Augmenter le niveau"), shortcut: "⇥") {
                popups.dismiss()
                controller.changeLevel(by: 1)
            }
            MenuRow(title: String(localized: "Diminuer le niveau"), shortcut: "⇧⇥") {
                popups.dismiss()
                controller.changeLevel(by: -1)
            }
        }
    }
}

struct InsertionRows: View {
    let controller: DocumentController
    let popups: PopupCenter

    var body: some View {
        row(String(localized: "Tableau")) { controller.insertTable() }
        row(String(localized: "Image…")) { ImageImport.run(controller) }
        row(String(localized: "Lien…"), shortcut: "⌘K") { controller.linkRequest += 1 }
        row(String(localized: "Séparateur")) { controller.insertDivider() }
        row(String(localized: "Saut de page")) { controller.insertPageBreak() }
    }

    func row(_ title: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        MenuRow(title: title, shortcut: shortcut, showsCheck: false) {
            popups.dismiss()
            action()
        }
    }
}

struct AlignmentRows: View {
    let controller: DocumentController
    let popups: PopupCenter

    var body: some View {
        ForEach(ParagraphAlignment.allCases, id: \.self) { alignment in
            MenuRow(title: alignment.label, isChecked: controller.activeAlignment == alignment) {
                popups.dismiss()
                controller.align(alignment)
            }
        }
    }
}

extension ParagraphAlignment {
    var label: String {
        switch self {
        case .left: String(localized: "Aligner à gauche")
        case .center: String(localized: "Centrer")
        case .right: String(localized: "Aligner à droite")
        }
    }
}

struct PanelButton<Panel: View>: View {
    let id: String
    let symbol: String
    let label: String
    var width: CGFloat = 200
    var isActive = false
    @ViewBuilder let panel: () -> Panel
    @Environment(PopupCenter.self) private var popups
    @State private var anchor = CGRect.zero

    var body: some View {
        ToolButton(isActive: isActive || popups.isOpen(id)) {
            popups.toggle(id, anchor: anchor) {
                MenuPanel(width: width, content: panel)
            }
        } label: {
            SymbolIcon(name: symbol, size: 15)
        }
        .accessibilityLabel(label)
        .readAnchor($anchor)
    }
}
