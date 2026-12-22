import Foundation
import Testing
@testable import DocCore

struct EditingTests {
    @Test func splittingGivesTheSecondPartANewIdentifier() {
        let engine = engine([text("Bonjour monde"), text("Fin")])
        let before = engine.order
        #expect(engine.split(at: at(0, 7)) == at(1, 0))
        #expect(engine.texts == ["Bonjour", " monde", "Fin"])
        #expect(engine.order[0] == before[0])
        #expect(engine.order[2] == before[1])
        #expect(!before.contains(engine.order[1]))
    }

    @Test func mergingKeepsTheFirstIdentifier() {
        let engine = engine([text("Un", .heading), text("milieu"), text("Deux", .quote)])
        let first = engine.order[0]
        #expect(engine.delete(DocumentRange(at(0, 2), at(2, 0))) == at(0, 2))
        #expect(engine.texts == ["UnDeux"])
        #expect(engine.kinds == [.heading])
        #expect(engine.order == [first])
    }

    @Test func mergingAnEmptyParagraphKeepsTheStyleOfTheText() {
        let engine = engine([text(""), text("Titre", .title)])
        let first = engine.order[0]
        engine.delete(DocumentRange(at(0, 0), at(1, 0)))
        #expect(engine.kinds == [.title])
        #expect(engine.order == [first])
        #expect(engine.texts == ["Titre"])
    }

    @Test func returnFollowsTheKindOfParagraph() {
        let engine = engine([text("Titre", .title), text("a", .bullet), text("", .quote), text("Section", .heading)])
        #expect(engine.split(at: at(3, 7)) == at(4, 0))
        #expect(engine.split(at: at(2, 0)) == at(2, 0))
        #expect(engine.split(at: at(1, 1)) == at(2, 0))
        #expect(engine.split(at: at(2, 0)) == at(2, 0))
        #expect(engine.split(at: at(0, 5)) == at(1, 0))
        #expect(engine.kinds == [.title, .body, .bullet, .body, .body, .heading, .body])
        engine.split(at: at(5, 3))
        #expect(engine.kinds[5...6] == [.heading, .heading])
    }

    @Test func returnInATableOrAroundAnObject() {
        let engine = engine([.table(TableBlock(rows: [[TableCell("ab"), TableCell("c")]])), .divider])
        #expect(engine.split(at: at(0, 1)) == at(0, 2))
        #expect(engine.content(at: 0).displayText == "a\u{2028}b\nc")
        #expect(engine.split(at: at(1, 1)) == at(2, 0))
        #expect(engine.split(at: at(1, 0)) == at(2, 0))
        #expect(engine.contents[1] == text(""))
        #expect(engine.contents[2] == .divider)
    }

    @Test func deletingAcrossObjects() {
        let table = BlockContent.table(TableBlock(rows: [[TableCell("ab"), TableCell("cd")]]))
        let first = engine([text("Avant"), .divider, table])
        first.delete(DocumentRange(at(0, 2), at(2, 4)))
        #expect(first.texts == ["Av", "\nd"])
        let second = engine([table, text("milieu"), text("Après")])
        second.delete(DocumentRange(at(0, 1), at(2, 2)))
        #expect(second.texts == ["a\n", "rès"])
        let third = engine([.divider, text("x"), .pageBreak])
        third.delete(DocumentRange(at(0, 0), at(2, 1)))
        #expect(third.contents == [text("")])
        let fourth = engine([text("abc"), .divider])
        fourth.delete(DocumentRange(at(0, 0), at(1, 0)))
        #expect(fourth.contents == [.divider])
        let fifth = engine([text("abc"), .divider])
        fifth.delete(DocumentRange(at(0, 1), at(1, 1)))
        #expect(fifth.texts == ["a"])
    }

    @Test func deletingAnObjectAlone() {
        let engine = engine([text("a"), .divider, text("b"), .pageBreak])
        #expect(engine.delete(DocumentRange(block: 1, 0..<1)) == at(1, 0))
        #expect(engine.delete(DocumentRange(block: 2, 0..<1)) == at(1, 1))
        #expect(engine.texts == ["a", "b"])
        #expect(engine.delete(DocumentRange(at(1, 1))) == at(1, 1))
        let alone = DocCoreTests.engine([.divider])
        #expect(alone.delete(DocumentRange(block: 0, 0..<1)) == at(0, 0))
        #expect(alone.contents == [text("")])
    }

    @Test func typingReplacesTheSelection() {
        let engine = engine([text("Bonjour"), text("monde")])
        #expect(engine.replace(DocumentRange(block: 0, 3..<7), with: "ne nuit") == at(0, 10))
        #expect(engine.replace(DocumentRange(at(0, 3), at(1, 2)), with: "-") == at(0, 4))
        #expect(engine.texts == ["Bon-nde"])
        #expect(engine.insert("", at: at(0, 2)) == at(0, 2))
    }

    @Test func typingNextToAnObjectStartsAParagraph() {
        let engine = engine([.divider])
        #expect(engine.insert("a", at: at(0, 1)) == at(1, 1))
        #expect(engine.insert("b", at: at(0, 0)) == at(0, 1))
        #expect(engine.texts.filter { $0 != BlockContent.objectCharacter } == ["b", "a"])
    }

    @Test func pastedBlocksAlwaysGetNewIdentifiers() {
        let engine = engine([text("Bonjour monde")])
        let known = Set(engine.order)
        let copied = engine.fragment(DocumentRange(block: 0, 0..<13))
        let caret = engine.insert([text("un", .heading), .divider, text("deux")], at: at(0, 7))
        #expect(engine.texts == ["Bonjourun", BlockContent.objectCharacter, "deux monde"])
        #expect(caret == at(2, 4))
        #expect(engine.order.filter(known.contains).count == 1)
        engine.insert(copied, at: at(2, 0))
        #expect(engine.texts[2] == "Bonjour mondedeux monde")
        #expect(Set(engine.order).count == engine.order.count)
    }

    @Test func pastingIntoAnEmptyParagraphKeepsTheStructure() {
        let engine = engine([text(""), text("fin")])
        let first = engine.order[0]
        #expect(engine.insert([text("Titre", .title), text("a", .bullet)], at: at(0, 0)) == at(1, 1))
        #expect(engine.kinds == [.title, .bullet, .body])
        #expect(!engine.order.contains(first))
        #expect(engine.insert([BlockContent](), at: at(0, 0)) == at(0, 0))
    }

    @Test func pastingOneLineStaysInline() {
        let engine = engine([text("ac", .quote)])
        #expect(engine.insert([text("b", .title)], at: at(0, 1)) == at(0, 2))
        #expect(engine.contents == [text("abc", .quote)])
        engine.insert([.divider], at: at(0, 1))
        #expect(engine.texts == ["a", BlockContent.objectCharacter, "bc"])
        #expect(engine.kinds == [.quote, nil, .quote])
    }

    @Test func pastingInsideATableStaysInTheCell() {
        let engine = engine([.table(TableBlock(rows: [[TableCell("a"), TableCell("b")]]))])
        let pasted: [BlockContent] = [text("un"), .divider, .table(TableBlock(rows: [[TableCell("x"), TableCell("y")]]))]
        engine.insert(pasted, at: at(0, 1))
        #expect(engine.texts == ["aun\u{2028}x y\nb"])
    }

    @Test func pastingBesideAnObject() {
        let engine = engine([.divider])
        #expect(engine.insert([text("a"), text("b")], at: at(0, 0)) == at(1, 1))
        #expect(engine.insert([text("c")], at: at(2, 1)) == at(3, 1))
        #expect(engine.texts == ["a", "b", BlockContent.objectCharacter, "c"])
    }

    @Test func formattingSpansParagraphsAndCells() {
        let engine = engine([text("abc"), .table(TableBlock(rows: [[TableCell("de"), TableCell("fg")]])), .divider])
        engine.format(DocumentRange(at(0, 1), at(1, 4))) { $0.traits.insert(.bold) }
        #expect(engine.contents[0].textBlock?.content.spans.map(\.range) == [1..<3])
        #expect(engine.contents[1].tableBlock?.rows[0].map { $0.content.spans.map(\.range) } == [[0..<2], [0..<1]])
        #expect(engine.inlineStyles(in: DocumentRange(at(0, 1), at(2, 1))) == [bold, bold, bold, .plain])
        let stamp = engine.document.latestStamp
        engine.format(DocumentRange(at(0, 1), at(0, 3))) { $0.traits.insert(.bold) }
        #expect(engine.document.latestStamp == stamp)
    }

    @Test func alignmentReachesEveryKindOfBlock() {
        let image = BlockContent.image(ImageBlock(image: ImageID(), width: 1, height: 1))
        let engine = engine([text("a"), .table(TableBlock(rows: [[TableCell("b"), TableCell("c")]])), image, .divider])
        engine.align(DocumentRange(at(0, 0), at(3, 1)), .right)
        #expect(engine.contents[0].textBlock?.alignment == .right)
        #expect(engine.contents[1].tableBlock?.rows[0].map(\.alignment) == [.right, .right])
        #expect(engine.contents[2].imageBlock?.alignment == .right)
        engine.updateTextBlocks(DocumentRange(at(0, 0), at(3, 0))) { $0.become(.quote) }
        #expect(engine.kinds == [.quote, nil, nil, nil])
    }

    @Test func typingContinuesTheStyleBeforeTheCaret() {
        let link = InlineStyle(link: "https://example.ch")
        let engine = engine([
            text(StyledText("abcd", spans: [StyleSpan(start: 0, length: 2, style: bold), StyleSpan(start: 2, length: 2, style: link)])),
            .table(TableBlock(rows: [[TableCell(StyledText("x", style: bold))]])),
            .divider,
            text(.placeholder("Nom", .bold)),
            text(""),
        ])
        #expect(engine.typingStyle(at: at(0, 2)) == bold)
        #expect(engine.typingStyle(at: at(0, 3)) == link)
        #expect(engine.typingStyle(at: at(0, 4)) == .plain)
        #expect(engine.typingStyle(at: at(1, 1)) == bold)
        #expect(engine.typingStyle(at: at(2, 0)) == .plain)
        #expect(engine.typingStyle(at: at(3, 3)) == bold)
        #expect(engine.typingStyle(at: at(4, 0)) == .plain)
    }

    @Test func fragmentsKeepOnlyWhatIsSelected() {
        let table = TableBlock(rows: [[TableCell("ab"), TableCell("cd")], [TableCell("ef"), TableCell("gh")]], widths: [1, 3])
        let engine = engine([.text(TextBlock(.body, "Objet", isSubject: true)), .table(table), .divider, text("fin")])
        #expect(engine.fragment(DocumentRange(at(0, 2), at(3, 0))) == [text("jet"), .table(table), .divider])
        #expect(engine.fragment(DocumentRange(block: 1, 0..<1)) == [text("a")])
        #expect(engine.fragment(DocumentRange(block: 1, 1..<4)) == [.table(TableBlock(rows: [[TableCell("ab"), TableCell("cd")]], widths: [1, 3]))])
        #expect(engine.fragment(DocumentRange(block: 1, 4..<7))[0].tableBlock?.rowCount == 2)
        #expect(engine.fragment(DocumentRange(at(2, 1), at(3, 1))) == [text("f")])
    }

    @Test func movingBlocks() {
        let engine = engine([text("a"), text("b"), text("c")])
        engine.move(0, to: 2)
        #expect(engine.texts == ["b", "c", "a"])
        engine.move(2, to: 0)
        engine.move(1, to: 1)
        engine.move(9, to: 0)
        #expect(engine.texts == ["a", "b", "c"])
    }

    @Test func positionsStayInsideTheDocument() {
        let engine = engine([text("abc")])
        #expect(engine.clamped(at(5, 9)) == at(0, 3))
        #expect(engine.clamped(at(-1, -4)) == at(0, 0))
        let range = DocumentRange(at(0, 2), at(0, 1))
        #expect(range.start < range.end)
        let anchored = engine.anchor(range)
        engine.insert([text("avant")], at: 0)
        #expect(engine.resolve(anchored) == DocumentRange(at(1, 1), at(1, 2)))
        engine.remove(1..<2)
        #expect(engine.resolve(anchored) == DocumentRange(at(0, 0)))
    }
}

struct UndoTests {
    @Test func everyEditCanBeRevertedAndRedone() {
        let engine = engine([text("Bonjour"), .divider, text("monde")])
        let before = engine.contents
        let order = engine.order
        let edit = engine.record {
            engine.split(at: at(0, 3))
            engine.delete(DocumentRange(at(1, 0), at(3, 2)))
            engine.move(0, to: 1)
            engine.setTitle("Titre")
            engine.setFormat(.a5)
            engine.setFont(.georgia)
        }
        let after = engine.contents
        #expect(after != before)
        let redo = engine.revert(edit)
        #expect(engine.contents == before)
        #expect(engine.order == order)
        #expect(engine.document.title.value == nil)
        #expect(engine.document.format.value == .a4)
        #expect(engine.document.font.value == .helveticaNeue)
        let undo = engine.revert(redo)
        #expect(engine.contents == after)
        #expect(engine.document.title.value == "Titre")
        engine.revert(undo)
        #expect(engine.contents == before)
    }

    @Test func editsWithoutEffectAreEmpty() {
        let engine = engine([text("a")])
        let edit = engine.record {
            engine.setContent(text("b"), at: 0)
            engine.setContent(text("a"), at: 0)
            engine.setTitle(nil)
            engine.setFormat(.a4)
            engine.setFont(.helveticaNeue)
        }
        #expect(edit.isEmpty)
        #expect(engine.revert(edit).isEmpty)
        let nested = engine.record {
            #expect(engine.record { engine.setContent(text("c"), at: 0) }.isEmpty)
        }
        #expect(!nested.isEmpty)
    }

    @Test func undoKeepsWhatAnotherMacWrote() {
        let mine = engine([text("un"), text("deux")])
        let theirs = twin(mine)
        let edit = mine.record { mine.insert("!", at: at(0, 2)) }
        theirs.insert("?", at: at(1, 4))
        mine.merge(theirs.document)
        mine.revert(edit)
        #expect(mine.texts == ["un", "deux?"])
    }

    @Test func imagesInsideAnEditAreKnown() {
        let image = ImageID()
        let engine = engine([.image(ImageBlock(image: image, width: 1, height: 1)), text("a")])
        #expect(engine.record { engine.remove(0..<1) }.images == [image])
    }

    @Test func replacingContentsTouchesOnlyTheDifference() {
        let engine = engine([text("a"), text("b"), text("c")])
        let order = engine.order
        engine.replaceContents(with: [text("a"), text("x"), text("y"), text("c")])
        #expect(engine.texts == ["a", "x", "y", "c"])
        #expect(engine.order[0] == order[0])
        #expect(engine.order[1] == order[1])
        #expect(engine.order[3] == order[2])
        engine.replaceContents(with: [text("c")])
        #expect(engine.texts == ["c"])
        engine.replaceContents(with: [])
        #expect(engine.contents == [text("")])
    }
}
