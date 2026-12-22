import AppKit
import DocCore
import DocStore
import SwiftUI
import Testing

final class Drag: NSObject, NSDraggingInfo {
    let draggingPasteboard = NSPasteboard.withUniqueName()
    let draggingLocation: NSPoint
    let draggingSource: Any?
    let draggingDestinationWindow: NSWindow?
    let draggingSourceOperationMask: NSDragOperation
    let draggedImageLocation = NSPoint.zero
    let draggedImage: NSImage? = nil
    let draggingSequenceNumber = 1
    var draggingFormation = NSDraggingFormation.default
    var animatesToDestination = false
    var numberOfValidItemsForDrop = 1
    let springLoadingHighlight = NSSpringLoadingHighlight.none

    init(at location: NSPoint, in window: NSWindow, from source: Any? = nil, operation: NSDragOperation = .copy) {
        draggingLocation = location
        draggingSource = source
        draggingDestinationWindow = window
        draggingSourceOperationMask = operation
    }

    func slideDraggedImage(to screenPoint: NSPoint) {}
    func enumerateDraggingItems(options enumOpts: NSDraggingItemEnumerationOptions, for view: NSView?, classes classArray: [AnyClass], searchOptions: [NSPasteboard.ReadingOptionKey: Any], using block: (NSDraggingItem, Int, UnsafeMutablePointer<ObjCBool>) -> Void) {}
    func resetSpringLoading() {}
}

@MainActor
struct DropTests {
    func drag(_ harness: EditorHarness, _ block: Int, _ offset: Int, from source: Any? = nil, operation: NSDragOperation = .copy) -> Drag {
        Drag(at: harness.event(.leftMouseUp, block: block, offset: offset).event.locationInWindow, in: harness.window, from: source, operation: operation)
    }

    @Test
    func textFilesOpenAsDocuments() throws {
        let folder = try Folder()
        let harness = EditorHarness([.body("Ici")])
        let file = try folder.write("# Note", "note.md")
        var opened: [URL] = []
        harness.editor.onImport = {
            opened = $0
            return true
        }
        let drag = drag(harness, 0, 1)
        drag.draggingPasteboard.writeObjects([file as NSURL])
        #expect(harness.view.performDragOperation(drag))
        #expect(opened.map(\.lastPathComponent) == ["note.md"])
        #expect(harness.texts == ["Ici"])
    }

    @Test
    func imagesLandInThePage() throws {
        let folder = try Folder()
        let harness = EditorHarness([.body("Avant après")])
        harness.editor.onImport = { _ in false }
        let drag = drag(harness, 0, 5)
        try drag.draggingPasteboard.writeObjects([folder.write(Picture.png(), "plage.png") as NSURL])
        #expect(harness.view.performDragOperation(drag))
        #expect(harness.controller.engine.contents.compactMap(\.imageBlock).map(\.name) == ["plage"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func textMovesInsideTheDocumentAndIsCopiedFromElsewhere() {
        let harness = EditorHarness([.body("un deux"), .body("fin")])
        harness.select(0, 0, to: (0, 2))
        let move = drag(harness, 1, 0, from: harness.view, operation: [.move, .copy])
        #expect(harness.view.writeSelection(to: move.draggingPasteboard, types: [.string]))
        #expect(harness.view.performDragOperation(move))
        #expect(harness.texts == [" deux", "unfin"])
        let copy = drag(harness, 1, 0)
        copy.draggingPasteboard.setString("Du ", forType: .string)
        #expect(harness.view.performDragOperation(copy))
        #expect(harness.texts == [" deux", "Du unfin"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func trashedDocumentsRefuseContent() {
        let harness = EditorHarness([.body("Ici")])
        harness.controller.trash(at: Date())
        let drag = drag(harness, 0, 1)
        drag.draggingPasteboard.setString("Non", forType: .string)
        #expect(!harness.view.performDragOperation(drag))
        #expect(harness.texts == ["Ici"])
    }
}

@MainActor
struct ResponderTests {
    @Test
    func lineAndPageBreaksHaveTheirKeys() {
        let harness = EditorHarness([.body("")])
        harness.type("a")
        harness.view.insertLineBreak(nil)
        harness.type("b")
        harness.view.insertNewlineIgnoringFieldEditor(nil)
        harness.type("c")
        harness.view.insertParagraphSeparator(nil)
        harness.type("d")
        harness.view.insertContainerBreak(nil)
        harness.type("e")
        #expect(harness.texts == ["a\u{2028}b\u{2028}c", "d", BlockContent.objectCharacter, "e"])
        #expect(harness.controller.pageCount == 2)
        #expect(harness.mismatch == nil)
    }

    @Test
    func theSystemServicesReadAndReplaceTheSelection() {
        let harness = EditorHarness([.body("un deux")])
        let pasteboard = NSPasteboard.withUniqueName()
        harness.select(0, 0, to: (0, 2))
        #expect(harness.view.writeSelection(to: pasteboard, types: [.string]))
        #expect(pasteboard.string(forType: .string) == "un")
        pasteboard.clearContents()
        pasteboard.setString("trois", forType: .string)
        #expect(harness.view.readSelection(from: pasteboard))
        #expect(harness.texts == ["trois deux"])
        harness.view.delete(nil)
        #expect(harness.texts == ["trois deux"])
        harness.select(0, 5, to: (0, 10))
        harness.view.delete(nil)
        #expect(harness.texts == ["trois"])
    }

    @Test
    func commandsFollowTheSelectionAndTheTrash() {
        let harness = EditorHarness([.body("un deux")])
        func allows(_ action: Selector) -> Bool {
            harness.view.validateUserInterfaceItem(NSMenuItem(title: "", action: action, keyEquivalent: ""))
        }
        let copy = #selector(NSText.copy(_:))
        let cut = #selector(NSText.cut(_:))
        #expect(!allows(copy) && !allows(cut))
        harness.select(0, 0, to: (0, 2))
        #expect(allows(copy) && allows(cut))
        harness.controller.trash(at: Date())
        harness.select(0, 0, to: (0, 2))
        #expect(allows(copy) && !allows(cut))
        #expect(!allows(#selector(NSText.paste(_:))))
        #expect(!allows(#selector(NSTextView.pasteAsPlainText(_:))))
        harness.type("x")
        harness.view.insertNewline(nil)
        #expect(harness.texts == ["un deux"])
    }

    @Test
    func deletingForwardMirrorsDeletingBackward() {
        let table = BlockContent.table(TableBlock(rowCount: 1, columnCount: 2))
        let harness = EditorHarness([.body("ab"), .body("cd"), table, .body("")])
        harness.select(0, 0)
        harness.view.deleteForward(nil)
        #expect(harness.texts[0] == "b")
        harness.select(0, 1)
        harness.view.deleteForward(nil)
        #expect(harness.texts[0] == "bcd")
        harness.select(0, 0, to: (0, 2))
        harness.view.deleteForward(nil)
        #expect(harness.texts[0] == "d")
        harness.select(1, 0)
        harness.type("x")
        harness.view.deleteForward(nil)
        #expect(harness.controller.engine.content(at: 1).tableBlock?.columnCount == 2)
        harness.select(1, 0)
        harness.view.deleteForward(nil)
        #expect(harness.controller.engine.content(at: 1) == table)
        #expect(harness.mismatch == nil)
    }

    @Test
    func aFieldIsDeletedWhole() {
        let field = BlockContent.text(TextBlock(.body, StyledText("À ") + .placeholder("Nom") + " ici"))
        let harness = EditorHarness([field])
        harness.select(0, 5)
        harness.view.deleteBackward(nil)
        #expect(harness.texts == ["À  ici"])
        harness.undo()
        harness.select(0, 2)
        harness.view.deleteForward(nil)
        #expect(harness.texts == ["À  ici"])
    }

    @Test
    func thePointerShowsWhatCanBeClicked() {
        let link = StyledText("lien", style: InlineStyle(link: "https://example.ch"))
        let harness = EditorHarness([.block(.checkbox, "Case"), .text(TextBlock(.body, link)), .divider])
        func cursor(_ block: Int, _ modifiers: NSEvent.ModifierFlags = [], shift: NSPoint = .zero) -> NSCursor? {
            let moved = harness.event(.mouseMoved, block: block, offset: 0, modifiers: modifiers, shift: shift)
            return harness.editor.cursor(for: moved.event, in: moved.view)
        }
        #expect(cursor(0, shift: NSPoint(x: -12, y: 0)) == .pointingHand)
        #expect(cursor(0) == nil)
        #expect(cursor(1) == nil)
        #expect(cursor(1, .command) == .pointingHand)
        #expect(cursor(2) == .arrow)
    }

    @Test
    func zoomStepsAndResets() {
        let harness = EditorHarness()
        let start = harness.editor.scroll.magnification
        harness.editor.zoom(.larger)
        #expect(harness.editor.scroll.magnification > start)
        harness.editor.zoom(.reset)
        #expect(harness.editor.scroll.magnification == start)
        harness.editor.zoom(.smaller)
        #expect(harness.editor.scroll.magnification < start)
        for _ in 0..<20 {
            harness.editor.zoom(.smaller)
        }
        #expect(harness.editor.scroll.magnification == 0.5)
        for _ in 0..<40 {
            harness.editor.zoom(.larger)
        }
        #expect(harness.editor.scroll.magnification == 2)
    }
}

@MainActor
struct ContextMenuClickTests {
    func open(_ harness: WindowHarness, _ target: ContextTarget) {
        harness.editor?.onContextMenu?(CGPoint(x: 500, y: 200), target)
        harness.settle()
    }

    func row(_ index: Int, separators: Int = 0) -> Double {
        200 + 5 + Double(index) * 27 + 13 + Double(separators) * 10
    }

    @Test
    func tablesGrowAndShrink() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        let index = try #require(controller.engine.contents.firstIndex { $0.tableBlock != nil })
        func size() -> [Int] {
            controller.engine.content(at: index).tableBlock.map { [$0.rowCount, $0.columnCount] } ?? []
        }
        controller.select(DocumentRange(DocumentPosition(block: index, offset: 0)))
        for (row, expected) in [(3, [6, 3]), (4, [7, 3]), (5, [7, 4]), (6, [7, 5])] {
            open(harness, .table)
            harness.click(560, self.row(row, separators: 1))
            #expect(size() == expected)
        }
        open(harness, .table)
        harness.click(560, row(7, separators: 2))
        #expect(size() == [6, 5])
        open(harness, .table)
        harness.click(560, row(8, separators: 2))
        #expect(size() == [6, 4])
        open(harness, .table)
        harness.click(560, row(9, separators: 2))
        #expect(!controller.engine.contents.contains { $0.tableBlock != nil })
    }

    @Test
    func imagesAreResizedNamedAndRemoved() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        #expect(controller.insertImages([(Picture.png(), "Vue")]))
        let index = try #require(controller.engine.contents.firstIndex { $0.imageBlock != nil })
        let width = try #require(controller.engine.content(at: index).imageBlock?.width)
        func act(_ row: Int, separators: Int) {
            controller.select(DocumentRange(block: index, 0..<1))
            open(harness, .image)
            harness.click(560, self.row(row, separators: separators))
        }
        act(3, separators: 1)
        #expect(controller.engine.content(at: index).imageBlock?.width == width * 1.25)
        act(4, separators: 1)
        #expect(controller.engine.content(at: index).imageBlock?.width == width)
        act(5, separators: 1)
        #expect(harness.popups.isOpen("image"))
        (harness.window.firstResponder as? NSTextView)?.selectAll(nil)
        harness.type("La plage")
        harness.key(36, "\r")
        #expect(controller.engine.content(at: index).imageBlock?.name == "La plage")
        act(6, separators: 2)
        #expect(!controller.engine.contents.contains { $0.imageBlock != nil })
    }

    @Test
    func correctionsAndLinksAreOffered() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        let editor = try #require(harness.editor)
        controller.select(DocumentRange(block: 1, 0..<4))
        let range = editor.layout.characters(in: controller.selection)
        open(harness, .misspelling(range, ["Sept", "Dix"]))
        harness.click(560, row(0))
        #expect(controller.engine.content(at: 1).displayText.hasPrefix("Sept jours"))
        controller.select(DocumentRange(block: 1, 0..<4))
        open(harness, .text)
        harness.click(560, row(3, separators: 1))
        #expect(harness.popups.isOpen("link"))
        controller.select(DocumentRange(block: 1, 0..<4))
        #expect(controller.setLink("example.ch"))
        harness.popups.dismiss()
        harness.settle()
        controller.select(DocumentRange(block: 1, 0..<4))
        controller.linkRequest += 1
        harness.settle()
        harness.snapshot("panel-link-existing")
        #expect((harness.window.firstResponder as? NSTextView)?.string == "https://example.ch")
    }
}

@MainActor
struct SidebarNoticeTests {
    @Test(arguments: [true, false])
    func anotherAccountAsksBeforeActing(replaces: Bool) async throws {
        let library = Library.testing()
        let tests = try SyncTests()
        let sync = try tests.connect(library, account: .available("bob"), owner: "alice")
        #expect(await eventually { library.cloudStatus == .accountChanged })
        let harness = WindowHarness(library: library)
        let bottom = harness.hosting.bounds.height
        if replaces {
            harness.click(150, bottom - 34)
            #expect(library.cloudStatus == .accountChanged)
            harness.click(150, bottom - 34)
        } else {
            harness.click(50, bottom - 34)
        }
        #expect(await eventually { library.cloudStatus == .available })
        #expect(library.documents.isEmpty == replaces)
        _ = sync
    }

    @Test
    func noticesLeaveByThemselves() async {
        let harness = WindowHarness()
        harness.library.notice = "Export impossible"
        harness.library.cloudStatus = .signedOut
        harness.snapshot("window-notice")
        #expect(await eventually { harness.library.notice == nil })
    }
}
