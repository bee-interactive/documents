import AppKit
import DocCore
import Testing

@MainActor
struct EditorTests {
    static let sentence = "Le tram monte lentement vers les belvédères, puis redescend vers le fleuve. "

    @Test
    func typingUpdatesOnlyTheCurrentBlock() {
        let harness = EditorHarness([.body("Un"), .body("Deux"), .body("Trois")])
        let before = harness.controller.engine.document.blocks
        harness.select(1, 4)
        harness.type("bis")
        #expect(harness.texts == ["Un", "Deuxbis", "Trois"])
        let after = harness.controller.engine.document.blocks
        let changed = after.filter { before[$0.key]?.content.stamp != $0.value.content.stamp }
        #expect(changed.map(\.key) == [harness.ids[1]])
        #expect(harness.mismatch == nil)
    }

    @Test
    func writingThreePagesMovesTheCaretFromPageToPage() {
        let harness = EditorHarness()
        for index in 0..<46 {
            harness.type("Paragraphe \(index). ")
            harness.view.insertText(String(repeating: Self.sentence, count: 2), replacementRange: NSRange(location: NSNotFound, length: 0))
            harness.type("\n")
        }
        harness.type("Fin")
        #expect(harness.editor.pages.count >= 3)
        #expect(harness.texts.count == 47)
        #expect(harness.window.firstResponder === harness.editor.pages.last?.text)
        #expect(harness.mismatch == nil)
        harness.controller.select(DocumentRange(DocumentPosition(block: 0, offset: 0)))
        #expect(harness.window.firstResponder === harness.editor.pages.first?.text)
        for _ in 0..<150 {
            harness.view.moveDown(nil)
        }
        #expect(harness.window.firstResponder === harness.editor.pages.last?.text)
        #expect(harness.controller.selection.start.block == 46)
        harness.view.moveToBeginningOfDocument(nil)
        #expect(harness.controller.selection == DocumentRange(DocumentPosition(block: 0, offset: 0)))
        harness.view.selectAll(nil)
        #expect(harness.controller.selection.end == DocumentPosition(block: 46, offset: 3))
        harness.view.deleteBackward(nil)
        #expect(harness.texts == [""])
        #expect(harness.editor.pages.count == 1)
        harness.undo()
        #expect(harness.texts.count == 47)
        #expect(harness.mismatch == nil)
    }

    @Test
    func typingInOnePauseIsUndoneAtOnce() {
        let harness = EditorHarness([.body("Bonjour")])
        harness.select(0, 7)
        harness.type(" Lisbonne")
        harness.undo()
        #expect(harness.texts == ["Bonjour"])
        #expect(harness.controller.selection == DocumentRange(DocumentPosition(block: 0, offset: 7)))
        harness.redo()
        #expect(harness.texts == ["Bonjour Lisbonne"])
        #expect(!harness.controller.undoManager.canRedo)
        #expect(harness.mismatch == nil)
    }

    @Test
    func undoingAShortcutRestoresTheTypedCharacters() {
        let harness = EditorHarness()
        harness.type("# ")
        #expect(harness.kinds == [.title])
        #expect(harness.texts == [""])
        harness.undo()
        #expect(harness.kinds == [.body])
        #expect(harness.texts == ["# "])
        #expect(harness.mismatch == nil)
    }

    @Test(arguments: [("# ", TextKind.title), ("## ", .subtitle), ("### ", .heading), ("- ", .bullet), ("1. ", .numbered), ("[] ", .checkbox), ("> ", .quote)])
    func shortcutsWorkWhileTyping(typed: String, kind: TextKind) {
        let harness = EditorHarness()
        harness.type(typed + "Texte")
        #expect(harness.kinds == [kind])
        #expect(harness.texts == ["Texte"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func threeDashesBecomeADivider() {
        let harness = EditorHarness()
        harness.type("---")
        #expect(harness.controller.engine.contents == [.divider, .text(TextBlock())])
        harness.type("Suite")
        #expect(harness.texts.last == "Suite")
        harness.undo()
        harness.undo()
        #expect(harness.texts == ["---"])
    }

    @Test
    func returnLeavesHeadingsAndEmptyListItems() {
        let harness = EditorHarness()
        harness.type("# Titre\nCorps\n- Un\nDeux\n\nFin")
        #expect(harness.kinds == [.title, .body, .bullet, .bullet, .body])
        #expect(harness.texts == ["Titre", "Corps", "Un", "Deux", "Fin"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func tabChangesTheListLevel() {
        let harness = EditorHarness([.block(.bullet, "Un")])
        harness.view.insertTab(nil)
        #expect(harness.controller.engine.content(at: 0).textBlock?.level == 1)
        for _ in 0..<5 {
            harness.view.insertTab(nil)
        }
        #expect(harness.controller.engine.content(at: 0).textBlock?.level == 3)
        harness.view.insertBacktab(nil)
        #expect(harness.controller.engine.content(at: 0).textBlock?.level == 2)
        harness.view.deleteBackward(nil)
        #expect(harness.controller.engine.content(at: 0).textBlock?.level == 1)
        harness.view.deleteBackward(nil)
        harness.view.deleteBackward(nil)
        #expect(harness.kinds == [.body])
        #expect(harness.mismatch == nil)
    }

    @Test
    func tabTypesATabInPlainText() {
        let harness = EditorHarness([.body("Un")])
        harness.select(0, 2)
        harness.view.insertTab(nil)
        #expect(harness.texts == ["Un\t"])
    }

    @Test
    func tabMovesBetweenCellsAndAddsARow() {
        let harness = EditorHarness([.table(TableBlock(rowCount: 2, columnCount: 2)), .text(TextBlock())])
        harness.type("A")
        harness.view.insertTab(nil)
        harness.type("B")
        harness.view.insertTab(nil)
        harness.type("C")
        harness.view.insertTab(nil)
        harness.type("D")
        harness.view.insertTab(nil)
        harness.type("E")
        let table = harness.controller.engine.content(at: 0).tableBlock
        #expect(table?.rows.map { $0.map(\.content.text) } == [["A", "B"], ["C", "D"], ["E", ""]])
        harness.view.insertBacktab(nil)
        #expect(harness.controller.activeTable?.position == CellPosition(row: 1, column: 1))
        #expect(harness.mismatch == nil)
    }

    @Test
    func deletingInACellNeverChangesTheTable() {
        let harness = EditorHarness([.table(TableBlock(rowCount: 2, columnCount: 2)), .text(TextBlock())])
        harness.type("A")
        for _ in 0..<4 {
            harness.view.deleteBackward(nil)
            harness.view.deleteForward(nil)
        }
        #expect(harness.controller.engine.content(at: 0) == .table(TableBlock(rowCount: 2, columnCount: 2)))
        harness.type("un\ndeux")
        #expect(harness.controller.engine.content(at: 0).tableBlock?.rows[0][0].content.text == "un\u{2028}deux")
        #expect(harness.mismatch == nil)
    }

    @Test
    func deletingAcrossParagraphsKeepsTheFirstIdentifier() {
        let harness = EditorHarness([.body("Premier"), .body("Second")])
        let first = harness.ids[0]
        harness.select(1, 0)
        harness.view.deleteBackward(nil)
        #expect(harness.texts == ["PremierSecond"])
        #expect(harness.ids == [first])
        #expect(harness.controller.selection.start.offset == 7)
        harness.undo()
        harness.select(0, 7)
        harness.view.deleteForward(nil)
        #expect(harness.texts == ["PremierSecond"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func splittingGivesTheSecondPartANewIdentifier() {
        let harness = EditorHarness([.body("PremierSecond")])
        let first = harness.ids[0]
        harness.select(0, 7)
        harness.view.insertNewline(nil)
        #expect(harness.texts == ["Premier", "Second"])
        #expect(harness.ids[0] == first)
        #expect(harness.ids[1] != first)
    }

    @Test
    func objectsAreSelectedThenDeleted() {
        let harness = EditorHarness([.body("Avant"), .divider, .body("Après")])
        harness.select(2, 0)
        harness.view.deleteBackward(nil)
        #expect(harness.texts == ["Avant", "Après"])
        harness.undo()
        harness.select(1, 0, to: (1, 1))
        harness.view.deleteBackward(nil)
        #expect(harness.texts == ["Avant", "Après"])
        harness.undo()
        harness.select(1, 1)
        harness.type("Entre")
        #expect(harness.texts == ["Avant", BlockContent.objectCharacter, "Entre", "Après"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func stylesApplyToTheSelectionAndToTheNextLetters() {
        let harness = EditorHarness([.body("Un mot gras")])
        harness.select(0, 7, to: (0, 11))
        harness.controller.toggle(.bold)
        #expect(harness.controller.selection == DocumentRange(block: 0, 7..<11))
        #expect(harness.view.selectedRange() == NSRange(location: 7, length: 4))
        #expect(harness.controller.activeStyle.traits == .bold)
        harness.controller.toggle(.bold)
        #expect(harness.controller.activeStyle == .plain)
        harness.select(0, 11)
        harness.controller.toggle(.italic)
        harness.type("si")
        harness.controller.toggle(.italic)
        harness.type(" et")
        let content = harness.controller.engine.content(at: 0).textBlock?.content
        #expect(content?.text == "Un mot grassi et")
        #expect(content?.runs.filter { $0.style.traits == .italic }.map(\.range) == [11..<13])
        #expect(harness.mismatch == nil)
    }

    @Test
    func composedAccentsReachTheDocumentOnlyOnceFinished() {
        let harness = EditorHarness([.body("caf")])
        harness.select(0, 3)
        let none = NSRange(location: NSNotFound, length: 0)
        harness.view.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: none)
        #expect(harness.editor.isComposing)
        #expect(harness.texts == ["caf"])
        harness.view.insertText("é", replacementRange: none)
        #expect(!harness.editor.isComposing)
        #expect(harness.texts == ["café"])
        harness.view.setMarkedText("^", selectedRange: NSRange(location: 1, length: 0), replacementRange: none)
        harness.controller.toggle(.bold)
        #expect(harness.texts == ["café^"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func composingOverSeveralParagraphsReplacesThem() {
        let harness = EditorHarness([.body("Un"), .body("Deux")])
        harness.select(0, 1, to: (1, 2))
        let none = NSRange(location: NSNotFound, length: 0)
        harness.view.setMarkedText("^", selectedRange: NSRange(location: 1, length: 0), replacementRange: none)
        harness.view.insertText("ê", replacementRange: none)
        #expect(harness.texts == ["Uêux"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func quotesAndApostrophesFollowFrenchTypography() {
        let harness = EditorHarness()
        harness.type("L'été, \"oui\"")
        #expect(harness.texts == ["L’été, «\u{A0}oui\u{A0}»"])
        harness.undo()
        #expect(harness.texts == ["L’été, «\u{A0}oui\""])
        harness.controller.smartTypography = { false }
        harness.type("'")
        #expect(harness.texts == ["L’été, «\u{A0}oui\"'"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func theZoomFitsNarrowWindowsAndKeepsAChosenValue() {
        #expect(DeskScrollView.fittingZoom(page: 635, available: 1000) == 1)
        #expect(abs(DeskScrollView.fittingZoom(page: 635, available: 552) - 0.869) < 0.001)
        #expect(DeskScrollView.fittingZoom(page: 635, available: 100) == 0.5)
        #expect(DeskScrollView.fittingZoom(page: 0, available: 100) == 1)
        #expect(abs(DeskScrollView.stepped(1, up: true) - 1.1) < 0.0001)
        #expect(abs(DeskScrollView.stepped(0.869, up: true) - 0.9) < 0.0001)
        #expect(abs(DeskScrollView.stepped(0.869, up: false) - 0.8) < 0.0001)
        #expect(DeskScrollView.stepped(2, up: true) == 2)
        #expect(DeskScrollView.stepped(0.5, up: false) == 0.5)
        let harness = EditorHarness()
        harness.editor.scroll.setFrameSize(NSSize(width: 500, height: 600))
        #expect(harness.editor.scroll.magnification < 0.8)
        harness.editor.scroll.zoom(up: true)
        let chosen = harness.editor.scroll.magnification
        harness.editor.scroll.setFrameSize(NSSize(width: 900, height: 600))
        #expect(harness.editor.scroll.magnification == chosen)
        harness.editor.scroll.resetZoom()
        #expect(harness.editor.scroll.magnification == 1)
    }

    @Test
    func typingStaysFastInAHundredPages() {
        var contents: [BlockContent] = []
        for index in 0..<1_100 {
            contents.append(index % 12 == 0 ? .block(.heading, "Partie \(index)") : .body(String(repeating: Self.sentence, count: 3 + index % 4)))
        }
        let harness = EditorHarness(contents)
        #expect(harness.editor.pages.count >= 100)
        harness.select(5, 10)
        let clock = ContinuousClock()
        var slowest = Duration.zero
        let total = clock.measure {
            for character in String(repeating: "abcdefghi ", count: 20) {
                let time = clock.measure {
                    harness.type(String(character))
                }
                slowest = max(slowest, time)
            }
        }
        print("MESURE \(harness.editor.pages.count) pages, frappe moyenne \(total / 200), pire \(slowest)")
        #expect(total / 200 < .milliseconds(16))
        #expect(harness.mismatch == nil)
    }
}
