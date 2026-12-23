import AppKit
import DocCore

struct AccessibleItem: Equatable {
    let range: NSRange
    let label: String
}

extension PageEditor {
    func accessibilityNotes(for index: Int) -> [NSAttributedString.Key: Any] {
        guard let block = controller.engine.content(at: index).textBlock else {
            return [:]
        }
        switch block.kind {
        case .title, .subtitle, .heading, .quote:
            return [.accessibilityCustomText: [block.kind.label]]
        case .bullet, .numbered, .checkbox:
            let start = layout.characters(of: index).location
            let decoration = layout.storage.attribute(.blockDecoration, at: start, effectiveRange: nil) as? BlockDecoration
            let prefix = block.kind == .checkbox ? (block.isChecked ? String(localized: "Case cochée") : String(localized: "Case non cochée")) : decoration?.label ?? "•"
            return [
                .accessibilityListItemPrefix: NSAttributedString(string: prefix),
                .accessibilityListItemIndex: accessibilityListIndex(of: index),
                .accessibilityListItemLevel: block.level + 1,
            ]
        case .body:
            return [:]
        }
    }

    func accessibilityListIndex(of index: Int) -> Int {
        var first = index
        while first > 0, controller.engine.content(at: first - 1).textBlock?.kind.isList == true {
            first -= 1
        }
        return index - first
    }

    func accessibilityLabel(for content: BlockContent) -> String? {
        switch content {
        case .text:
            nil
        case let .table(table):
            String(localized: "Tableau, \(table.rowCount) lignes, \(table.columnCount) colonnes")
        case let .image(image):
            image.name.isEmpty ? String(localized: "Image") : String(localized: "Image, \(image.name)")
        case .divider:
            String(localized: "Séparateur")
        case .pageBreak:
            String(localized: "Saut de page")
        }
    }

    func annotate(_ text: NSMutableAttributedString, from location: Int) {
        guard text.length > 0 else {
            return
        }
        let whole = NSRange(location: location, length: text.length)
        for index in layout.block(at: location)...layout.block(at: NSMaxRange(whole) - 1) {
            let characters = layout.characters(of: index)
            let content = controller.engine.content(at: index)
            if case let .table(table) = content {
                for row in 0..<table.rowCount {
                    for column in 0..<table.columnCount {
                        let position = CellPosition(row: row, column: column)
                        let cell = layout.characters(in: controller.cellRange(position, in: table, at: index))
                        note(NSRange(location: cell.location, length: cell.length + 1), in: whole, of: text, [.accessibilityCustomText: [String(localized: "Ligne \(row + 1), colonne \(column + 1)")]])
                    }
                }
            } else if let label = accessibilityLabel(for: content) {
                note(characters, in: whole, of: text, [.accessibilityCustomText: [label]])
            } else {
                note(characters, in: whole, of: text, accessibilityNotes(for: index))
            }
        }
    }

    func note(_ range: NSRange, in whole: NSRange, of text: NSMutableAttributedString, _ attributes: [NSAttributedString.Key: Any]) {
        let part = NSIntersectionRange(range, whole)
        guard part.length > 0, !attributes.isEmpty else {
            return
        }
        text.addAttributes(attributes, range: NSRange(location: part.location - whole.location, length: part.length))
    }

    func accessibleItems(_ type: NSAccessibilityCustomRotor.RotorType) -> [AccessibleItem] {
        var items: [AccessibleItem] = []
        var wasList = false
        for (index, content) in controller.engine.contents.enumerated() {
            let block = content.textBlock
            let isList = block?.kind.isList == true
            switch type {
            case .heading:
                if let block, [.title, .subtitle, .heading].contains(block.kind), !block.content.isEmpty {
                    items.append(AccessibleItem(range: layout.characters(of: index), label: block.content.text))
                }
            case .list:
                if let block, isList, !wasList {
                    items.append(AccessibleItem(range: layout.characters(of: index), label: block.content.text))
                }
            case .table:
                if content.tableBlock != nil, let label = accessibilityLabel(for: content) {
                    items.append(AccessibleItem(range: layout.characters(of: index), label: label))
                }
            case .image:
                if content.imageBlock != nil, let label = accessibilityLabel(for: content) {
                    items.append(AccessibleItem(range: layout.characters(of: index), label: label))
                }
            default:
                break
            }
            wasList = isList
        }
        return items
    }

    static func next(in items: [AccessibleItem], from current: NSRange?, backward: Bool, matching filter: String) -> AccessibleItem? {
        let items = filter.isEmpty ? items : items.filter { $0.label.localizedStandardContains(filter) }
        guard let current, current.location != NSNotFound else {
            return backward ? items.last : items.first
        }
        return backward ? items.last { $0.range.location < current.location } : items.first { $0.range.location > current.location }
    }
}

final class PageRotors: NSObject, NSAccessibilityCustomRotorItemSearchDelegate {
    static let types: [NSAccessibilityCustomRotor.RotorType] = [.heading, .list, .table, .image]

    weak var editor: PageEditor?

    init(editor: PageEditor) {
        self.editor = editor
    }

    var rotors: [NSAccessibilityCustomRotor] {
        Self.types.map { NSAccessibilityCustomRotor(rotorType: $0, itemSearchDelegate: self) }
    }

    func rotor(_ rotor: NSAccessibilityCustomRotor, resultFor searchParameters: NSAccessibilityCustomRotor.SearchParameters) -> NSAccessibilityCustomRotor.ItemResult? {
        guard let editor else {
            return nil
        }
        let found = PageEditor.next(
            in: editor.accessibleItems(rotor.type),
            from: searchParameters.currentItem?.targetRange,
            backward: searchParameters.searchDirection == .previous,
            matching: searchParameters.filterString
        )
        guard let found else {
            return nil
        }
        let result = NSAccessibilityCustomRotor.ItemResult(targetElement: editor.pages[editor.layout.page(at: found.range.location)].text)
        result.targetRange = found.range
        result.customLabel = found.label
        return result
    }
}

extension PageTextView {
    override func accessibilityLabel() -> String? {
        String(localized: "Texte")
    }

    override func accessibilityAttributedString(for range: NSRange) -> NSAttributedString? {
        guard let text = super.accessibilityAttributedString(for: range), let editor, NSMaxRange(range) <= editor.layout.storage.length else {
            return super.accessibilityAttributedString(for: range)
        }
        let annotated = NSMutableAttributedString(attributedString: text)
        editor.annotate(annotated, from: range.location)
        return annotated
    }

    override func accessibilityCustomRotors() -> [NSAccessibilityCustomRotor] {
        super.accessibilityCustomRotors() + (editor?.rotors.rotors ?? [])
    }

    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        guard let controller = editor?.controller, !controller.isTrashed, controller.activeKind == .checkbox else {
            return super.accessibilityCustomActions()
        }
        let toggle = NSAccessibilityCustomAction(name: String(localized: "Cocher ou décocher")) { [weak controller] in
            controller?.toggleCheckboxes()
            return controller != nil
        }
        return (super.accessibilityCustomActions() ?? []) + [toggle]
    }
}
