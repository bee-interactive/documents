import AppKit
import DocCore
import Testing

@MainActor
struct CommandTests {
    @Test
    func rowsAndColumnsComeAndGo() throws {
        let harness = EditorHarness([.table(TableBlock(rowCount: 2, columnCount: 2)), .body("Fin")])
        harness.select(0, 0)
        harness.type("A")
        harness.controller.insertRow(below: true)
        harness.controller.insertColumn(right: true)
        #expect(harness.controller.activeTable?.position == CellPosition(row: 1, column: 1))
        harness.controller.insertRow(below: false)
        harness.controller.insertColumn(right: false)
        var table = try #require(harness.controller.engine.content(at: 0).tableBlock)
        #expect(table.rowCount == 4)
        #expect(table.columnCount == 4)
        #expect(table[CellPosition(row: 0, column: 0)].content.text == "A")
        #expect(harness.mismatch == nil)
        harness.controller.deleteRow()
        harness.controller.deleteColumn()
        table = try #require(harness.controller.engine.content(at: 0).tableBlock)
        #expect(table.rowCount == 3)
        #expect(table.columnCount == 3)
        for _ in 0..<3 {
            harness.controller.deleteRow()
        }
        #expect(harness.controller.engine.contents.compactMap(\.tableBlock).isEmpty)
        #expect(harness.mismatch == nil)
        harness.controller.insertRow(below: true)
        harness.controller.deleteColumn()
        #expect(harness.texts.last == "Fin")
        for _ in 0..<9 {
            harness.undo()
        }
        #expect(harness.controller.engine.content(at: 0).tableBlock?.rowCount == 2)
        #expect(harness.mismatch == nil)
    }

    @Test
    func deletingTheLastColumnRemovesTheTable() {
        let harness = EditorHarness([.body("Avant"), .table(TableBlock(rowCount: 2, columnCount: 1)), .body("Fin")])
        harness.select(1, 0)
        harness.controller.deleteColumn()
        #expect(harness.texts == ["Avant", "Fin"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func linksAreAddedChangedAndRemoved() {
        let harness = EditorHarness([.body("Voir le site maintenant")])
        harness.select(0, 8, to: (0, 12))
        #expect(!harness.controller.setLink("pas un lien"))
        #expect(harness.controller.setLink("example.ch"))
        #expect(harness.controller.activeLink == "https://example.ch")
        harness.select(0, 10)
        #expect(harness.controller.setLink("https://interactive.swiss/a"))
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.style(at: 9).link == "https://interactive.swiss/a")
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.style(at: 13).link == nil)
        harness.controller.removeLink()
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.style(at: 9) == .plain)
        harness.select(0, 23)
        #expect(harness.controller.setLink("camille@example.ch"))
        #expect(harness.text(0) == "Voir le site maintenant" + "camille@example.ch")
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.style(at: 25).link == "mailto:camille@example.ch")
        #expect(harness.mismatch == nil)
    }

    @Test
    func colorsAndHighlightsApplyToTheSelection() {
        let harness = EditorHarness([.body("Rouge et jaune")])
        harness.select(0, 0, to: (0, 5))
        harness.controller.setTextColor(Swatches.texts[0])
        harness.controller.setHighlight(Swatches.highlights[0])
        #expect(harness.controller.activeStyle.color == Swatches.texts[0])
        #expect(harness.controller.activeStyle.highlight == Swatches.highlights[0])
        harness.controller.setTextColor(nil)
        harness.controller.setHighlight(nil)
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.spans.isEmpty == true)
        #expect(harness.mismatch == nil)
    }

    @Test
    func alignmentCoversEverythingSelected() {
        let harness = EditorHarness([.body("Un"), .image(ImageBlock(image: ImageID(), width: 20, height: 20)), .body("Deux")])
        harness.select(0, 0, to: (2, 1))
        harness.controller.align(.center)
        #expect(harness.controller.activeAlignment == .center)
        #expect(harness.controller.engine.content(at: 1).imageBlock?.alignment == .center)
        harness.select(2, 0)
        harness.controller.align(.right)
        harness.select(0, 0, to: (2, 1))
        #expect(harness.controller.activeAlignment == .center)
        #expect(harness.mismatch == nil)
    }

    @Test
    func listsAreToggled() {
        let harness = EditorHarness([.body("Un"), .body("Deux")])
        harness.select(0, 0, to: (1, 4))
        harness.controller.toggleList(.numbered)
        #expect(harness.kinds == [.numbered, .numbered])
        harness.controller.toggleList(.checkbox)
        harness.controller.toggleCheckboxes()
        #expect(harness.controller.engine.contents.allSatisfy { $0.textBlock?.isChecked == true })
        harness.controller.toggleCheckboxes()
        #expect(harness.controller.engine.contents.allSatisfy { $0.textBlock?.isChecked == false })
        harness.controller.toggleList(.checkbox)
        #expect(harness.kinds == [.body, .body])
        #expect(!harness.controller.changeLevel(by: 1))
        #expect(harness.mismatch == nil)
    }

    @Test
    func aClickTicksACheckbox() {
        let harness = EditorHarness([.block(.checkbox, "Pain"), .block(.checkbox, "Lait")])
        harness.click(1, 0, shift: NSPoint(x: -13, y: 0))
        #expect(harness.controller.engine.contents.map { $0.textBlock?.isChecked } == [false, true])
        harness.click(1, 0, shift: NSPoint(x: -13, y: 0))
        #expect(harness.controller.engine.contents.map { $0.textBlock?.isChecked } == [false, false])
        #expect(harness.selection.start.block == 0)
    }

    @Test
    func imagesResizeWithinThePage() throws {
        let harness = EditorHarness([.image(ImageBlock(image: ImageID(), width: 200, height: 100)), .body("")])
        harness.click(0, 0, shift: NSPoint(x: 20, y: 0))
        #expect(harness.controller.selectedImage?.index == 0)
        harness.controller.scaleImage(by: 1.25)
        #expect(harness.controller.engine.content(at: 0).imageBlock?.width == 250)
        #expect(harness.controller.engine.content(at: 0).imageBlock?.height == 125)
        for _ in 0..<8 {
            harness.controller.scaleImage(by: 1.25)
        }
        let largest = try #require(harness.controller.engine.content(at: 0).imageBlock)
        #expect(abs(largest.width - PageFormat.a4.contentWidth) < 0.01)
        #expect(abs(largest.width / largest.height - 2) < 0.01)
        harness.controller.setImageName("Plage", at: 0)
        #expect(harness.controller.engine.content(at: 0).imageBlock?.name == "Plage")
        harness.controller.setImageName("Non", at: 1)
        #expect(harness.mismatch == nil)
        harness.controller.deleteText(harness.selection)
        #expect(harness.controller.engine.contents.compactMap(\.imageBlock).isEmpty)
    }

    @Test
    func theCornersOfAnImageResizeIt() throws {
        let harness = EditorHarness([.image(ImageBlock(image: ImageID(), width: 200, height: 100)), .body("")])
        harness.select(0, 0, to: (0, 1))
        let handles = harness.editor.handles
        #expect(handles.superview != nil)
        let corner = handles.corners(handles.picture)[3]
        func event(_ type: NSEvent.EventType, _ delta: Double) -> NSEvent {
            let point = handles.convert(NSPoint(x: corner.x + delta, y: corner.y), to: nil)
            return NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: harness.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        handles.mouseDown(with: event(.leftMouseDown, 0))
        handles.mouseDragged(with: event(.leftMouseDragged, 50))
        #expect(handles.shown.width == 250)
        handles.mouseUp(with: event(.leftMouseUp, 50))
        #expect(harness.controller.engine.content(at: 0).imageBlock?.width == 250)
        #expect(ImageHandles.width(from: 100, delta: 10, left: true, alignment: .left, limits: 24...450) == 90)
        #expect(ImageHandles.width(from: 100, delta: 10, left: false, alignment: .center, limits: 24...450) == 120)
        #expect(ImageHandles.width(from: 100, delta: 900, left: false, alignment: .left, limits: 24...450) == 450)
        handles.mouseDown(with: event(.leftMouseDown, 300))
        handles.mouseUp(with: event(.leftMouseUp, 300))
        #expect(harness.controller.engine.content(at: 0).imageBlock?.width == 250)
        harness.select(1, 0)
        #expect(handles.superview == nil || handles.isHidden)
    }

    @Test
    func aDraggedSelectionMoves() {
        let harness = EditorHarness([.body("Un deux"), .body("Trois")])
        harness.controller.move(DocumentRange(block: 0, 2..<7), to: DocumentPosition(block: 1, offset: 5))
        #expect(harness.texts == ["Un", "Trois deux"])
        harness.controller.move(DocumentRange(block: 1, 5..<10), to: DocumentPosition(block: 1, offset: 7))
        #expect(harness.texts == ["Un", "Trois deux"])
        harness.undo()
        #expect(harness.texts == ["Un deux", "Trois"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func theContextMenuKnowsWhatIsUnderThePointer() {
        let harness = EditorHarness([.body("Du texte tout simple"), .table(TableBlock(rowCount: 1, columnCount: 2)), .image(ImageBlock(image: ImageID(), width: 60, height: 60)), .divider, .body("")])
        harness.view.isContinuousSpellCheckingEnabled = false
        #expect(harness.rightClick(0, 4) == .text)
        #expect(harness.selection == DocumentRange(DocumentPosition(block: 0, offset: 4)))
        harness.select(0, 0, to: (0, 8))
        #expect(harness.rightClick(0, 4) == .text)
        #expect(harness.selection == DocumentRange(block: 0, 0..<8))
        #expect(harness.rightClick(1, 0) == .table)
        #expect(harness.rightClick(2, 0) == .image)
        #expect(harness.controller.selectedImage?.index == 2)
        #expect(harness.rightClick(3, 0) == .object)
    }

    @Test
    func misspelledWordsOfferCorrections() throws {
        let harness = EditorHarness([.body("Une phrazze ici")])
        harness.view.isContinuousSpellCheckingEnabled = true
        NSSpellChecker.shared.automaticallyIdentifiesLanguages = false
        #expect(NSSpellChecker.shared.setLanguage("fr"))
        guard case let .misspelling(range, _) = harness.rightClick(0, 6) else {
            Issue.record("Le mot n’est pas signalé")
            return
        }
        #expect(range == NSRange(location: 4, length: 7))
        #expect(harness.selection == DocumentRange(block: 0, 4..<11))
        harness.editor.replaceMisspelling(range, with: "phrase")
        #expect(harness.text(0) == "Une phrase ici")
        harness.undo()
        harness.editor.ignore(range)
        #expect(harness.rightClick(0, 6) == .text)
    }

    @Test
    func anObjectAtTheEndAlwaysLetsYouWriteAfterIt() {
        let harness = EditorHarness([.body("Avant"), .divider])
        harness.select(1, 0, to: (1, 1))
        harness.controller.appendParagraph()
        harness.type("Après")
        #expect(harness.texts.last == "Après")
        #expect(harness.kinds == [.body, nil, .body])
        #expect(harness.mismatch == nil)
    }

    @Test
    func theDownArrowLeavesAFinalTable() {
        let harness = EditorHarness([.body("Avant"), .table(TableBlock(rowCount: 2, columnCount: 2))])
        harness.select(1, 0)
        harness.type("Date")
        harness.view.moveDown(nil)
        #expect(harness.kinds == [.body, nil])
        harness.view.moveDown(nil)
        harness.type("Après")
        #expect(harness.kinds == [.body, nil, .body])
        #expect(harness.texts.last == "Après")
        #expect(harness.mismatch == nil)
        harness.controller.undo()
        harness.controller.undo()
        harness.select(1, 7)
        harness.type("Vevey")
        harness.view.moveDown(nil)
        harness.type("Fin")
        #expect(harness.texts.last == "Fin")
        #expect(harness.mismatch == nil)
        let narrow = EditorHarness([.table(TableBlock(rowCount: 1, columnCount: 4))])
        narrow.select(0, 0)
        narrow.type("Une cellule assez longue pour tenir sur plusieurs lignes")
        narrow.select(0, 0)
        narrow.view.moveDown(nil)
        #expect(narrow.kinds == [nil])
        for _ in 0..<4 {
            narrow.view.moveDown(nil)
        }
        #expect(narrow.kinds == [nil, .body])
        #expect(narrow.selection == DocumentRange(DocumentPosition(block: 1, offset: 0)))
    }

    @Test
    func returnInsertsInsideAndAfterObjects() {
        let harness = EditorHarness([.divider, .body("Fin")])
        harness.select(0, 0, to: (0, 1))
        harness.controller.insertBreak()
        #expect(harness.kinds == [nil, .body, .body])
        harness.type("Entre")
        #expect(harness.texts == [BlockContent.objectCharacter, "Entre", "Fin"])
        harness.controller.insertPageBreak()
        #expect(harness.controller.pageCount == 2)
        #expect(harness.mismatch == nil)
    }
}

@MainActor
struct SearchTests {
    func harness() -> EditorHarness {
        EditorHarness([.block(.title, "Été à Nyon"), .body("L’été, l’ete et l’ÉTÉ."), .body("Hiver")])
    }

    @Test
    func matchesIgnoreCaseAndAccentsAcrossParagraphs() {
        let harness = harness()
        harness.controller.openSearch()
        harness.controller.search.query = "ete"
        harness.controller.refreshSearch()
        #expect(harness.controller.search.matches.count == 4)
        #expect(harness.controller.search.label == "1 sur 4" || harness.controller.search.label == "4")
        harness.controller.findNext()
        #expect(harness.selection == DocumentRange(block: 0, 0..<3))
        harness.controller.findNext()
        #expect(harness.selection.start.block == 1)
        #expect(harness.controller.search.label == "2 sur 4")
        harness.controller.findNext(backward: true)
        #expect(harness.selection.start.block == 0)
        harness.controller.findNext(backward: true)
        #expect(harness.controller.search.label == "4 sur 4")
        harness.controller.findNext()
        #expect(harness.controller.search.label == "1 sur 4")
        harness.controller.search.query = "zzz"
        harness.controller.refreshSearch()
        #expect(harness.controller.search.label == "Aucun")
        harness.controller.findNext()
        harness.controller.replaceMatch()
        harness.controller.replaceAll()
        harness.controller.closeSearch()
        #expect(harness.controller.search.matches.isEmpty)
        #expect(harness.texts == ["Été à Nyon", "L’été, l’ete et l’ÉTÉ.", "Hiver"])
    }

    @Test
    func replacingKeepsTheStyle() {
        let harness = harness()
        harness.select(1, 2, to: (1, 5))
        harness.controller.toggle(.bold)
        harness.controller.openSearch()
        #expect(harness.controller.search.query == "été")
        harness.controller.search.replacement = "automne"
        harness.controller.refreshSearch()
        harness.controller.replaceMatch()
        #expect(harness.text(1).hasPrefix("L’automne, "))
        #expect(harness.controller.engine.content(at: 1).textBlock?.content.style(at: 4).traits == .bold)
        harness.controller.replaceAll()
        #expect(harness.texts == ["automne à Nyon", "L’automne, l’automne et l’automne.", "Hiver"])
        #expect(harness.mismatch == nil)
        harness.undo()
        #expect(harness.text(0) == "Été à Nyon")
        #expect(harness.mismatch == nil)
    }

    @Test
    func theBarOpensEmptyWithoutSelection() {
        let harness = harness()
        harness.controller.openSearch()
        #expect(harness.controller.search.label.isEmpty)
        #expect(harness.controller.search.focusRequest == 1)
        harness.view.cancelOperation(nil)
        #expect(!harness.controller.search.isShown)
    }
}
