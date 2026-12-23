import DocCore
import SwiftUI

extension PageFormat {
    var label: String {
        switch self {
        case .a4: "A4"
        case .a5: "A5"
        case .letter: String(localized: "Lettre US")
        }
    }
}

struct MoreMenuButton: View {
    let controller: DocumentController?
    let library: Library
    var collapsed: [ToolbarGroup] = []
    @Environment(PopupCenter.self) private var popups
    @State private var anchor = CGRect.zero

    var body: some View {
        ToolButton(isActive: popups.isOpen("more"), action: open) {
            SymbolIcon(name: "ellipsis.circle", size: 15)
        }
        .accessibilityLabel("Autres actions")
        .readAnchor($anchor)
    }

    func open() {
        guard let controller else {
            return
        }
        popups.toggle("more", anchor: anchor) {
            MoreMenu(controller: controller, library: library, popups: popups, collapsed: collapsed)
        }
    }
}

struct MoreMenu: View {
    enum Page {
        case root
        case alignment
        case lists
        case insertion
        case format
        case font
        case export
    }

    let controller: DocumentController
    let library: Library
    let popups: PopupCenter
    var collapsed: [ToolbarGroup] = []
    @State var page = Page.root

    var body: some View {
        MenuPanel(width: 230) {
            switch page {
            case .root where controller.isTrashed: trashed
            case .root: root
            case .alignment:
                back(String(localized: "Alignement"))
                AlignmentRows(controller: controller, popups: popups)
            case .lists:
                back(String(localized: "Listes"))
                ListRows(controller: controller, popups: popups)
            case .insertion:
                back(String(localized: "Insertion"))
                InsertionRows(controller: controller, popups: popups)
            case .format:
                back(String(localized: "Format de page"))
                ForEach(PageFormat.allCases, id: \.self) { format in
                    MenuRow(title: format.label, isChecked: controller.format == format) {
                        popups.dismiss()
                        controller.setFormat(format)
                    }
                }
            case .font:
                back(String(localized: "Police"))
                ForEach(DocumentFont.allCases, id: \.self) { font in
                    MenuRow(title: font.rawValue, isChecked: controller.font == font) {
                        popups.dismiss()
                        controller.setFont(font)
                    }
                }
            case .export:
                back(String(localized: "Exporter"))
                ForEach([OutputRequest.word, .pdf, .markdown], id: \.self) { request in
                    row(request.format + "…") { library.output(request, of: controller) }
                }
            }
        }
    }

    @ViewBuilder var trashed: some View {
        row(String(localized: "Restaurer")) { library.restore(controller) }
        MenuSeparator()
        ConfirmingRow(title: String(localized: "Supprimer définitivement"), confirmation: String(localized: "Confirmer la suppression")) {
            popups.dismiss()
            library.destroy(controller)
        }
    }

    @ViewBuilder var root: some View {
        if !collapsed.isEmpty {
            ForEach(collapsed, id: \.self) { group in
                switch group {
                case .alignment: MenuDisclosure(title: String(localized: "Alignement")) { page = .alignment }
                case .lists: MenuDisclosure(title: String(localized: "Listes")) { page = .lists }
                case .insertion: MenuDisclosure(title: String(localized: "Insertion")) { page = .insertion }
                case .style, .character: EmptyView()
                }
            }
            MenuSeparator()
        }
        MenuDisclosure(title: String(localized: "Format de page"), value: controller.format.label) { page = .format }
        MenuDisclosure(title: String(localized: "Police"), value: controller.font.rawValue) { page = .font }
        row(String(localized: "Historique…")) {
            library.select(controller)
            library.history = controller
        }
        MenuSeparator()
        row(OutputRequest.print.title, shortcut: "⌘P") { library.output(.print, of: controller) }
        MenuDisclosure(title: String(localized: "Exporter")) { page = .export }
        row(String(localized: "Dupliquer")) { library.duplicate(controller) }
        MenuSeparator()
        MenuRow(title: String(localized: "Supprimer"), isDestructive: true, showsCheck: false) {
            popups.dismiss()
            library.delete(controller)
        }
    }

    func row(_ title: String, shortcut: String? = nil, action: @escaping () -> Void) -> some View {
        MenuRow(title: title, shortcut: shortcut, showsCheck: false) {
            popups.dismiss()
            action()
        }
    }

    func back(_ title: String) -> some View {
        Button {
            page = .root
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(Color(Palette.secondaryText))
            .padding(.horizontal, 8)
            .frame(height: 26)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Retour")
    }
}

struct MenuDisclosure: View {
    let title: String
    var value: String?
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(Palette.text))
                Spacer(minLength: 8)
                if let value {
                    Text(value)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(Palette.secondaryText))
                }
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Color(Palette.secondaryText))
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering ? Color(Palette.menuHover) : .clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
        .accessibilityValue(value ?? "")
        .onHover { isHovering = $0 }
    }
}

struct ConfirmingRow: View {
    let title: String
    let confirmation: String
    let action: () -> Void
    @State private var isArmed = false

    var body: some View {
        MenuRow(title: isArmed ? confirmation : title, isDestructive: true, showsCheck: false) {
            if isArmed {
                action()
            } else {
                isArmed = true
            }
        }
    }
}
