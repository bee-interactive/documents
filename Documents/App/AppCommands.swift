import AppKit
import DocCore
import SwiftUI

enum SpellChecking {
    static let preparedKey = "spellingPrepared"
    static let languageKey = "spellingLanguage"

    static func prepare(defaults: UserDefaults = .standard, checker: NSSpellChecker = .shared, language: DocumentLanguage = .current) {
        let prepared = defaults.string(forKey: languageKey) ?? (defaults.bool(forKey: preparedKey) ? DocumentLanguage.french.rawValue : nil)
        guard prepared != language.rawValue else {
            return
        }
        checker.automaticallyIdentifiesLanguages = false
        checker.setLanguage(language.rawValue)
        defaults.set(language.rawValue, forKey: languageKey)
    }
}

struct SettingsCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Réglages…") {
                openWindow(id: SettingsView.windowID)
            }
            .keyboardShortcut(",")
        }
        CommandGroup(replacing: .help) {}
    }
}

struct FileCommands: Commands {
    let library: Library
    let preferences: Preferences

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Nouveau document") { library.create() }
                .keyboardShortcut("n")
            Menu("Nouvelle lettre") {
                ForEach(LetterTemplate.allCases, id: \.self) { template in
                    Button(template.title) { library.create(template, sender: preferences.sender) }
                }
            }
            Button("Importer…") { FileImport.run(library) }
                .keyboardShortcut("o")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Fermer") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w")
            Divider()
            Menu("Exporter") {
                output("Word…", .word)
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                output("PDF…", .pdf)
                output("Markdown…", .markdown)
            }
            .disabled(library.selected?.isTrashed ?? true)
        }
        CommandGroup(replacing: .printItem) {
            output(OutputRequest.print.title, .print)
                .keyboardShortcut("p")
                .disabled(library.selected?.isTrashed ?? true)
        }
    }

    func output(_ title: String, _ request: OutputRequest) -> some View {
        Button(title) {
            if let controller = library.selected {
                library.output(request, of: controller)
            }
        }
    }
}

enum EditRouter {
    static func undo(_ controller: DocumentController?, window: NSWindow? = NSApp.keyWindow) {
        guard let field = window?.firstResponder as? NSTextView, !(field is PageTextView) else {
            controller?.undo()
            return
        }
        field.undoManager?.undo()
    }

    static func redo(_ controller: DocumentController?, window: NSWindow? = NSApp.keyWindow) {
        guard let field = window?.firstResponder as? NSTextView, !(field is PageTextView) else {
            controller?.redo()
            return
        }
        field.undoManager?.redo()
    }
}

struct EditCommands: Commands {
    let library: Library

    var body: some Commands {
        CommandGroup(replacing: .undoRedo) {
            Button(String(localized: "menu.undo", defaultValue: "Annuler")) { EditRouter.undo(library.selected) }
                .keyboardShortcut("z")
            Button("Rétablir") { EditRouter.redo(library.selected) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
        }
        CommandGroup(after: .pasteboard) {
            Button("Coller sans le style") { NSApp.sendAction(#selector(NSTextView.pasteAsPlainText(_:)), to: nil, from: nil) }
                .keyboardShortcut("v", modifiers: [.command, .option, .shift])
        }
        CommandGroup(replacing: .textEditing) {
            Button("Rechercher dans le document") { library.selected?.openSearch() }
                .keyboardShortcut("f")
            Button("Résultat suivant") { library.selected?.findNext() }
                .keyboardShortcut("g")
            Button("Résultat précédent") { library.selected?.findNext(backward: true) }
                .keyboardShortcut("g", modifiers: [.command, .shift])
            Button("Rechercher un document") { library.focusSearch() }
                .keyboardShortcut("f", modifiers: [.command, .shift])
            Divider()
            Menu("Orthographe") {
                Button("Orthographe et grammaire") { NSApp.sendAction(#selector(NSText.showGuessPanel(_:)), to: nil, from: nil) }
                    .keyboardShortcut(":", modifiers: .command)
                Button("Vérifier pendant la saisie") { NSApp.sendAction(#selector(NSTextView.toggleContinuousSpellChecking(_:)), to: nil, from: nil) }
            }
        }
    }
}

struct ViewCommands: Commands {
    let library: Library

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            Button(library.isSidebarVisible ? "Masquer la barre latérale" : "Afficher la barre latérale") {
                library.toggleSidebar()
            }
            .keyboardShortcut("s", modifiers: [.command, .control])
            Divider()
            Button(String(localized: "zoom.in", defaultValue: "Agrandir")) { library.selected?.editor?.zoom(.larger) }
                .keyboardShortcut("+")
            Button(String(localized: "zoom.out", defaultValue: "Réduire")) { library.selected?.editor?.zoom(.smaller) }
                .keyboardShortcut("-")
            Button("Taille réelle") { library.selected?.editor?.zoom(.reset) }
                .keyboardShortcut("0")
            Divider()
        }
    }
}

struct FormatCommands: Commands {
    let library: Library

    var body: some Commands {
        CommandMenu("Format") {
            Button("Corps") { library.selected?.setKind(.body) }
                .keyboardShortcut("0", modifiers: [.command, .option])
            Button("Titre") { library.selected?.setKind(.title) }
                .keyboardShortcut("1", modifiers: [.command, .option])
            Button("Sous-titre") { library.selected?.setKind(.subtitle) }
                .keyboardShortcut("2", modifiers: [.command, .option])
            Button("Intertitre") { library.selected?.setKind(.heading) }
                .keyboardShortcut("3", modifiers: [.command, .option])
            Button("Citation") { library.selected?.setKind(.quote) }
            Divider()
            Button("Gras") { library.selected?.toggle(.bold) }
                .keyboardShortcut("b")
            Button("Italique") { library.selected?.toggle(.italic) }
                .keyboardShortcut("i")
            Button("Souligné") { library.selected?.toggle(.underline) }
                .keyboardShortcut("u")
            Button("Barré") { library.selected?.toggle(.strikethrough) }
                .keyboardShortcut("x", modifiers: [.command, .shift])
            Button("Lien…") { library.selected?.linkRequest += 1 }
                .keyboardShortcut("k")
            Divider()
            Menu("Alignement") {
                ForEach(ParagraphAlignment.allCases, id: \.self) { alignment in
                    Button(alignment.label) { library.selected?.align(alignment) }
                }
            }
            Menu("Listes") {
                ForEach(TextKind.lists, id: \.self) { kind in
                    Button(kind.label) { library.selected?.toggleList(kind) }
                }
                Divider()
                Button("Cocher ou décocher") { library.selected?.toggleCheckboxes() }
                    .keyboardShortcut(.return)
            }
            Menu("Insertion") {
                Button("Tableau") { library.selected?.insertTable() }
                Button("Image…") {
                    if let controller = library.selected, !controller.isTrashed {
                        ImageImport.run(controller)
                    }
                }
                Button("Séparateur") { library.selected?.insertDivider() }
                Button("Saut de page") { library.selected?.insertPageBreak() }
            }
            Menu("Tableau") {
                Button("Insérer une ligne au-dessus") { library.selected?.insertRow(below: false) }
                Button("Insérer une ligne en dessous") { library.selected?.insertRow(below: true) }
                Button("Insérer une colonne à gauche") { library.selected?.insertColumn(right: false) }
                Button("Insérer une colonne à droite") { library.selected?.insertColumn(right: true) }
                Divider()
                Button("Supprimer la ligne") { library.selected?.deleteRow() }
                Button("Supprimer la colonne") { library.selected?.deleteColumn() }
            }
            Menu("Image") {
                Button("Agrandir") { library.selected?.scaleImage(by: 1.25) }
                Button("Réduire") { library.selected?.scaleImage(by: 0.8) }
            }
        }
    }
}
