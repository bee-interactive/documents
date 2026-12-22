import AppKit
import DocCore
import DocStore

final class KeyableWindow: NSWindow {
    override var canBecomeKey: Bool {
        true
    }
}

@MainActor
final class EditorHarness {
    let controller: DocumentController
    let editor: PageEditor
    let window: KeyableWindow

    init(_ contents: [BlockContent] = [.text(TextBlock())], format: PageFormat = .a4, versions: HistoryStore? = nil, images: ImageLibrary = ImageLibrary()) {
        var clock = HybridLogicalClock(node: UUID())
        var document = TextDocument(contents: contents, stamp: clock.tick())
        document.format = Register(format, stamp: clock.tick())
        controller = DocumentController(document: document, node: clock.node, images: images)
        controller.history = versions.map { HistoryRecorder(store: $0, id: document.id) }
        editor = PageEditor(controller: controller)
        controller.editor = editor
        window = KeyableWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 700), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        editor.scroll.frame = NSRect(x: 0, y: 0, width: 900, height: 700)
        window.contentView = editor.scroll
        editor.focusText()
    }

    var view: PageTextView {
        editor.active
    }

    var texts: [String] {
        controller.engine.contents.map(\.displayText)
    }

    var kinds: [TextKind?] {
        controller.engine.contents.map { $0.textBlock?.kind }
    }

    var ids: [BlockID] {
        controller.engine.order
    }

    func type(_ text: String) {
        for character in text {
            if character == "\n" {
                view.insertNewline(nil)
            } else {
                view.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            }
        }
    }

    func select(_ block: Int, _ offset: Int, to end: (Int, Int)? = nil) {
        let start = DocumentPosition(block: block, offset: offset)
        controller.select(DocumentRange(start, end.map { DocumentPosition(block: $0.0, offset: $0.1) } ?? start))
    }

    func undo() {
        controller.undoManager.undo()
    }

    func redo() {
        controller.undoManager.redo()
    }

    var mismatch: String? {
        let engine = controller.engine
        let expected = PageLayout(image: { _ in nil })
        expected.update(ids: engine.order, contents: engine.contents, format: engine.document.format.value, font: engine.document.font.value)
        let layout = editor.layout
        if layout.storage.string != expected.storage.string {
            return "texte"
        }
        if layout.limits != expected.limits {
            return "pages \(layout.limits) \(expected.limits)"
        }
        if layout.offsets != expected.offsets {
            return "positions"
        }
        if editor.pages.count != expected.containers.count {
            return "vues"
        }
        for index in 0..<layout.blocks.count {
            let text = layout.storage.attributedSubstring(from: layout.characters(of: index))
            if layout.renderer.content(from: text, like: engine.content(at: index)) != engine.content(at: index) {
                return "styles du bloc \(index)"
            }
            let other = expected.storage.attributedSubstring(from: expected.characters(of: index))
            var difference: String?
            for offset in 0..<text.length {
                let mine = text.attributes(at: offset, effectiveRange: nil)
                let theirs = other.attributes(at: offset, effectiveRange: nil)
                for key in [NSAttributedString.Key.font, .underlineStyle, .strikethroughStyle, .blockDecoration] where !(mine[key] as? NSObject == theirs[key] as? NSObject) {
                    difference = "\(key.rawValue) au bloc \(index), \(offset)"
                }
                let first = mine[.paragraphStyle] as? NSParagraphStyle
                let second = theirs[.paragraphStyle] as? NSParagraphStyle
                if first?.headIndent != second?.headIndent || first?.alignment != second?.alignment || first?.paragraphSpacingBefore != second?.paragraphSpacingBefore || first?.minimumLineHeight != second?.minimumLineHeight {
                    difference = "paragraphe au bloc \(index), \(offset)"
                }
            }
            if let difference {
                return difference
            }
        }
        return nil
    }
}

extension BlockContent {
    static func body(_ text: String) -> BlockContent {
        .text(TextBlock(.body, StyledText(text)))
    }

    static func block(_ kind: TextKind, _ text: String) -> BlockContent {
        .text(TextBlock(kind, StyledText(text)))
    }
}
