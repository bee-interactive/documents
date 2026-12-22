import AppKit
import DocCore
import DocStore
import SwiftUI
import Testing

extension WindowHarness {
    func click(_ x: Double, _ y: Double, type: NSEvent.EventType = .leftMouseDown, modifiers: NSEvent.ModifierFlags = []) {
        present()
        let point = NSPoint(x: x, y: hosting.bounds.height - y)
        func event(_ type: NSEvent.EventType) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: point, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        }
        NSApp.sendEvent(event(type))
        NSApp.sendEvent(event(type == .rightMouseDown ? .rightMouseUp : .leftMouseUp))
        settle()
    }

    func row(_ index: Int, separators: Int = 0) -> Double {
        44 + 5 + Double(index) * 27 + 13 + Double(separators) * 10
    }

    func type(_ text: String) {
        for character in text {
            (window.firstResponder as? NSTextView)?.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
        }
        settle()
    }

    func key(_ code: UInt16, _ characters: String = "") {
        present()
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let event = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code)!
            NSApp.sendEvent(event)
        }
        settle()
    }
}

@MainActor
struct ToolbarClickTests {
    @Test
    func buttonsActWithoutLosingTheSelection() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        let range = DocumentRange(block: 1, 0..<9)
        controller.select(range)
        harness.click(818, 26)
        #expect(controller.activeStyle.traits.contains(.bold))
        harness.click(848, 26)
        harness.click(878, 26)
        #expect(controller.activeStyle.traits == [.bold, .italic, .underline])
        harness.click(1010, 26)
        #expect(controller.activeAlignment == .center)
        harness.click(1040, 26)
        #expect(controller.activeAlignment == .right)
        harness.click(980, 26)
        #expect(controller.activeAlignment == .left)
        #expect(controller.selection == range)
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
    }

    @Test
    func theStyleMenuChangesTheParagraph() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        controller.select(DocumentRange(block: 1, 0..<4))
        harness.click(750, 26)
        #expect(harness.popups.isOpen("style"))
        harness.click(740, harness.row(3))
        #expect(controller.engine.content(at: 1).textBlock?.kind == .heading)
        #expect(!harness.popups.isOpen("style"))
        #expect(controller.selection == DocumentRange(block: 1, 0..<4))
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
    }

    @Test
    func colorsComeFromThePalettes() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        controller.select(DocumentRange(block: 1, 0..<4))
        harness.click(908, 26)
        #expect(harness.popups.isOpen("text"))
        harness.click(922 - 23, 44 + 23)
        #expect(controller.activeStyle.color != nil)
        #expect(!harness.popups.isOpen("text"))
        harness.click(938, 26)
        #expect(harness.popups.isOpen("highlight"))
        harness.click(952 - 23, 44 + 23)
        #expect(controller.activeStyle.highlight != nil)
        #expect(controller.selection == DocumentRange(block: 1, 0..<4))
    }

    @Test
    func listsAndInsertionsComeFromTheirPanels() throws {
        let harness = WindowHarness()
        let controller = harness.library.create()
        harness.settle()
        harness.type("Pain")
        harness.click(1084, 26)
        #expect(harness.popups.isOpen("lists"))
        harness.click(1000, harness.row(1))
        #expect(controller.activeKind == .numbered)
        harness.click(1084, 26)
        harness.click(1000, harness.row(3, separators: 1))
        #expect(controller.engine.content(at: 0).textBlock?.level == 1)
        harness.click(1084, 26)
        harness.click(1000, harness.row(4, separators: 1))
        #expect(controller.engine.content(at: 0).textBlock?.level == 0)
        harness.click(1112, 26)
        #expect(harness.popups.isOpen("insertion"))
        harness.click(1000, harness.row(0))
        #expect(controller.engine.content(at: 1).tableBlock != nil)
        #expect(controller.activeTable?.position == CellPosition(row: 0, column: 0))
        harness.type("Jour")
        #expect(controller.engine.content(at: 1).tableBlock?[CellPosition(row: 0, column: 0)].content.text == "Jour")
    }
}

final class RecordingWindow: NSWindow {
    var keys: [UInt16] = []

    override var canBecomeKey: Bool {
        true
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            keys.append(event.keyCode)
        } else {
            super.sendEvent(event)
        }
    }
}

@MainActor
struct MoreMenuClickTests {
    @Test
    func aMenuLeftOpenDoesNotKeepEscape() {
        var center: PopupCenter? = PopupCenter()
        center?.installMonitor()
        weak let released = center
        center = nil
        #expect(released == nil)
        let window = RecordingWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: .titled, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.alphaValue = 0
        window.makeKeyAndOrderFront(nil)
        NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{1B}", charactersIgnoringModifiers: "\u{1B}", isARepeat: false, keyCode: 53)!)
        window.orderOut(nil)
        #expect(window.keys == [53])
    }

    @Test
    func theMoreMenuDrillsIntoFormatsAndFonts() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        harness.click(1154, 26)
        #expect(harness.popups.isOpen("more"))
        harness.click(1000, harness.row(0))
        harness.click(1000, harness.row(2))
        #expect(controller.format == .a5)
        harness.click(1154, 26)
        harness.click(1000, harness.row(1))
        harness.click(1000, harness.row(3))
        #expect(controller.font == DocumentFont.allCases[2])
        harness.click(1154, 26)
        harness.key(53, "\u{1B}")
        #expect(!harness.popups.isOpen("more"))
        harness.click(1154, 26)
        harness.click(1000, harness.row(2))
        #expect(harness.library.history === controller)
        harness.key(53, "\u{1B}")
        #expect(harness.library.history == nil)
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
    }

    @Test
    func theMoreMenuDuplicatesAndDeletes() {
        let harness = WindowHarness()
        harness.click(1154, 26)
        harness.click(1000, harness.row(5, separators: 1))
        #expect(harness.library.selected?.title == "Lisbonne en avril copie")
        harness.click(1154, 26)
        harness.click(1000, harness.row(6, separators: 2))
        #expect(harness.library.trashed.map(\.title) == ["Lisbonne en avril copie"])
        #expect(harness.library.selected?.isTrashed == false)
    }

    @Test
    func theTitleIsEditedInPlace() async throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        harness.click(300, 26)
        await harness.wait { !(harness.window.firstResponder is PageTextView) }
        let field = try #require(harness.window.firstResponder as? NSTextView)
        #expect(!(field is PageTextView))
        field.selectAll(nil)
        harness.type("Portugal")
        harness.key(36, "\r")
        #expect(controller.title == "Portugal")
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
        harness.click(300, 26)
        await harness.wait { !(harness.window.firstResponder is PageTextView) }
        harness.type("Non")
        harness.key(53, "\u{1B}")
        #expect(controller.title == "Portugal")
    }

    @Test
    func narrowWindowsMoveGroupsIntoTheMenu() throws {
        #expect(ToolbarLayout.hidden(in: 932, sidebar: true).isEmpty)
        #expect(ToolbarLayout.hidden(in: 552, sidebar: true) == [.lists, .insertion])
        #expect(ToolbarLayout.hidden(in: 500, sidebar: true).last == .insertion)
        #expect(ToolbarLayout.visible(in: 100, sidebar: false) == [.style, .character])
        #expect(ToolbarLayout.hidden(in: 800, sidebar: false).count <= ToolbarLayout.hidden(in: 700, sidebar: false).count)
        let harness = WindowHarness(size: CGSize(width: 800, height: 500))
        let controller = try #require(harness.library.selected)
        controller.select(DocumentRange(DocumentPosition(block: 1, offset: 0)))
        harness.click(774, 26)
        harness.click(650, harness.row(ToolbarLayout.hidden(in: 552, sidebar: true).count - 1))
        harness.snapshot("window-small-insertion")
        harness.click(650, harness.row(4))
        #expect(controller.engine.contents.contains { $0 == .divider })
    }
}

@MainActor
struct SidebarClickTests {
    @Test
    func rowsSelectAndOpenTheirMenu() throws {
        let harness = WindowHarness()
        let first = harness.library.visible[0], second = harness.library.visible[1]
        harness.click(124, 167)
        #expect(harness.library.selected === second)
        harness.click(124, 115, type: .rightMouseDown)
        #expect(harness.popups.isOpen("document-\(first.id)"))
        #expect(harness.library.selected === second)
        harness.snapshot("sidebar-menu")
        harness.popups.dismiss()
        harness.click(124, 167, modifiers: .control)
        #expect(harness.popups.isOpen("document-\(second.id)"))
    }

    @Test
    func theTrashOpensRestoresAndAsksBeforeDestroying() throws {
        let harness = WindowHarness()
        let first = harness.library.visible[0]
        harness.library.delete(first)
        harness.settle()
        harness.click(124, 90 + 49 + 12 + 3 + 14)
        #expect(harness.library.isTrashExpanded)
        harness.click(124, 90 + 49 + 12 + 6 + 28 + 25, type: .rightMouseDown)
        #expect(harness.popups.isOpen("document-\(first.id)"))
        harness.snapshot("sidebar-menu-trashed")
        let top = 90.0 + 49 + 12 + 6 + 28 + 25 + 4 + 5
        harness.click(200, top + 27 + 10 + 13)
        #expect(harness.library.documents.count == 2)
        harness.click(200, top + 27 + 10 + 13)
        #expect(harness.library.documents.count == 1)
    }

    @Test
    func clicksElsewhereAreLeftAlone() {
        let clicks = SecondaryClicks()
        var opened: [AnyHashable] = []
        clicks.handler = { id, _ in opened.append(id) }
        clicks.clip = CGRect(x: 0, y: 80, width: 248, height: 400)
        clicks.frames = ["a": CGRect(x: 10, y: 90, width: 228, height: 49), "hidden": CGRect(x: 10, y: 20, width: 228, height: 49)]
        #expect(!clicks.handle(.leftMouseDown, [], at: CGPoint(x: 100, y: 100)))
        #expect(!clicks.handle(.rightMouseDown, [], at: CGPoint(x: 100, y: 300)))
        #expect(!clicks.handle(.rightMouseDown, [], at: CGPoint(x: 100, y: 30)))
        #expect(clicks.handle(.rightMouseDown, [], at: CGPoint(x: 100, y: 100)))
        #expect(opened == ["a"])
        clicks.stop()
    }

    @Test
    func theSidebarHidesAndCreates() {
        let harness = WindowHarness()
        harness.click(221, 26)
        #expect(harness.library.documents.count == 3)
        #expect(harness.library.selected?.isBlank == true)
        harness.click(190, 26)
        #expect(!harness.library.isSidebarVisible)
        harness.snapshot("window-without-sidebar")
    }

    @Test
    func searchingFiltersTheList() {
        let harness = WindowHarness()
        harness.library.focusSearch()
        harness.settle()
        harness.type("cuisine")
        #expect(harness.library.query == "cuisine")
        #expect(harness.library.visible.count == 1)
    }
}

@MainActor
struct PanelClickTests {
    @Test
    func theLinkPanelAddsALink() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        controller.select(DocumentRange(block: 1, 0..<9))
        controller.linkRequest += 1
        harness.settle()
        #expect(harness.popups.isOpen("link"))
        harness.type("pas un lien")
        harness.key(36, "\r")
        #expect(harness.popups.isOpen("link"))
        harness.snapshot("panel-link")
        (harness.window.firstResponder as? NSTextView)?.selectAll(nil)
        harness.type("example.ch")
        harness.key(36, "\r")
        #expect(!harness.popups.isOpen("link"))
        #expect(controller.activeLink == "https://example.ch")
        #expect(controller.selection == DocumentRange(block: 1, 0..<9))
    }

    @Test
    func theSearchBarFindsWithReturn() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        controller.openSearch()
        harness.settle()
        harness.type("avril")
        #expect(controller.search.matches.count > 4)
        harness.key(36, "\r")
        harness.key(36, "\r")
        #expect(controller.search.index == 1)
        harness.key(53, "\u{1B}")
        #expect(!controller.search.isShown)
        #expect(harness.window.firstResponder === harness.editor?.pages[0].text)
    }

    @Test
    func theBlankPageLinksCreateALetter() throws {
        let harness = WindowHarness()
        harness.library.create()
        harness.settle()
        let editor = try #require(harness.editor)
        let origin = editor.pages[0].convert(NSPoint(x: PageFormat.margin + 30, y: PageFormat.margin + 14.85 + 20 + 8), to: harness.hosting)
        harness.click(origin.x, harness.hosting.isFlipped ? origin.y : harness.hosting.bounds.height - origin.y)
        #expect(harness.library.selected?.engine.placeholders.isEmpty == false)
        #expect(harness.library.selected?.engine.contents.contains { $0.displayText.hasPrefix("Avec mes") } == true)
    }

    @Test
    func theWarningOffersThreeWaysOut() throws {
        let harness = WindowHarness()
        let letter = harness.library.create(.simple, sender: Sender())
        harness.settle()
        harness.library.output(.pdf, of: letter)
        harness.settle()
        harness.key(53, "\u{1B}")
        #expect(harness.library.warning == nil)
        #expect(OutputWarningLayer.title(1) == "1 champ à compléter")
        #expect(OutputWarningLayer.title(3) == "3 champs à compléter")
    }

    @Test
    func historyShowsAndRestoresAVersion() throws {
        let folder = try Folder()
        let library = folder.library()
        let harness = WindowHarness(library: library)
        let controller = try #require(library.selected)
        controller.select(DocumentRange(DocumentPosition(block: 0, offset: 8)))
        harness.type(" et Porto")
        #expect(controller.history?.versions.count == 1)
        library.history = controller
        harness.settle()
        harness.snapshot("window-history-versions")
        let card = CGRect(x: (1180 - 900) / 2, y: (760 - 680) / 2, width: 900, height: 680)
        harness.click(card.maxX - 60, card.maxY - 27)
        #expect(library.history == nil)
        #expect(controller.title == "Lisbonne en avril")
        #expect(controller.history?.versions.count == 2)
    }
}
