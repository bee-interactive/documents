import AppKit
import DocCore
import SwiftUI

struct EditorContextMenu: View {
    let controller: DocumentController
    let editor: PageEditor
    let target: ContextTarget
    let popups: PopupCenter

    var body: some View {
        MenuPanel(width: 250) {
            if case let .misspelling(range, guesses) = target {
                spelling(range, guesses)
            }
            row(String(localized: "Couper"), shortcut: "⌘X") { controller.cutSelection(to: .general) }
                .disabled(controller.selection.isEmpty)
            row(String(localized: "Copier"), shortcut: "⌘C") { controller.copySelection(to: .general) }
                .disabled(controller.selection.isEmpty)
            row(String(localized: "Coller"), shortcut: "⌘V") { controller.paste(from: .general) }
            switch target {
            case .table: table
            case .image: image
            case .object: remove
            case .text, .misspelling: link
            }
        }
        .disabled(controller.isTrashed)
    }

    @ViewBuilder func spelling(_ range: NSRange, _ guesses: [String]) -> some View {
        ForEach(guesses, id: \.self) { guess in
            row(guess) { editor.replaceMisspelling(range, with: guess) }
        }
        row(String(localized: "Apprendre l’orthographe")) { editor.learn(range) }
        row(String(localized: "Ignorer")) { editor.ignore(range) }
        MenuSeparator()
    }

    @ViewBuilder var link: some View {
        MenuSeparator()
        row(controller.activeLink == nil ? String(localized: "Ajouter un lien…") : String(localized: "Modifier le lien…"), shortcut: "⌘K") { controller.linkRequest += 1 }
        if let url = controller.activeLink.flatMap(URL.init(string:)) {
            row(String(localized: "Ouvrir le lien")) { NSWorkspace.shared.open(url) }
        }
    }

    @ViewBuilder var table: some View {
        MenuSeparator()
        row(String(localized: "Insérer une ligne au-dessus")) { controller.insertRow(below: false) }
        row(String(localized: "Insérer une ligne en dessous")) { controller.insertRow(below: true) }
        row(String(localized: "Insérer une colonne à gauche")) { controller.insertColumn(right: false) }
        row(String(localized: "Insérer une colonne à droite")) { controller.insertColumn(right: true) }
        MenuSeparator()
        row(String(localized: "Supprimer la ligne"), isDestructive: true) { controller.deleteRow() }
        row(String(localized: "Supprimer la colonne"), isDestructive: true) { controller.deleteColumn() }
        row(String(localized: "Supprimer le tableau"), isDestructive: true) {
            if let index = controller.activeTable?.index {
                controller.deleteBlock(index)
            }
        }
    }

    @ViewBuilder var image: some View {
        MenuSeparator()
        row(String(localized: "Agrandir")) { controller.scaleImage(by: 1.25) }
        row(String(localized: "Réduire")) { controller.scaleImage(by: 0.8) }
        if let selected = controller.selectedImage, let anchor = editor.selectionFrame() {
            row(String(localized: "Description…")) {
                popups.toggle("image", anchor: anchor, edge: .leading) {
                    ImageNamePanel(controller: controller, index: selected.index, popups: popups, text: selected.image.name)
                }
            }
        }
        remove
    }

    @ViewBuilder var remove: some View {
        MenuSeparator()
        row(String(localized: "Supprimer"), isDestructive: true) { controller.deleteText(controller.selection) }
    }

    func row(_ title: String, shortcut: String? = nil, isDestructive: Bool = false, action: @escaping () -> Void) -> some View {
        MenuRow(title: title, shortcut: shortcut, isDestructive: isDestructive, showsCheck: false) {
            popups.dismiss()
            action()
        }
    }
}
