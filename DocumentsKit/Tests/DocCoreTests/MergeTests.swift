import Foundation
import Testing
@testable import DocCore

struct MergeTests {
    @Test func differentParagraphsBothSurvive() {
        let mine = engine([text("un"), text("deux")])
        let theirs = twin(mine)
        mine.insert("!", at: at(0, 2))
        theirs.insert("?", at: at(1, 4))
        let outcome = mine.merge(theirs.document)
        #expect(outcome.changed)
        #expect(outcome.lostHere.isEmpty)
        #expect(outcome.lostThere.isEmpty)
        #expect(mine.texts == ["un!", "deux?"])
        #expect(theirs.merge(mine.document).changed)
        #expect(theirs.document == mine.document)
        #expect(!theirs.merge(mine.document).changed)
    }

    @Test func theLatestVersionOfAParagraphWinsAndTheOtherIsReported() {
        let mine = engine([text("base")])
        let theirs = twin(mine)
        let id = mine.order[0]
        mine.setContent(text("ici"), at: 0)
        theirs.setContent(text("là"), at: 0)
        let original = theirs.document
        #expect(theirs.merge(mine.document).lostThere == [id])
        #expect(mine.merge(original).lostHere == [id])
        #expect(mine.texts == ["là"])
        #expect(theirs.texts == ["là"])
        #expect(theirs.merge(mine.document).lostThere.isEmpty)
        #expect(mine.document == theirs.document)
    }

    @Test func successiveEditsAreNotConflicts() {
        let mine = engine([text("base")])
        let theirs = twin(mine)
        mine.setContent(text("ici"), at: 0)
        theirs.merge(mine.document)
        theirs.setContent(text("puis là"), at: 0)
        let outcome = mine.merge(theirs.document)
        #expect(outcome.lostHere.isEmpty)
        #expect(mine.texts == ["puis là"])
    }

    @Test func aLaterEditBeatsADeletion() {
        let mine = engine([text("a"), text("b")])
        let theirs = twin(mine)
        let id = mine.order[1]
        mine.remove(1..<2)
        theirs.insert("!", at: at(1, 1))
        #expect(mine.merge(theirs.document).lostHere.isEmpty)
        #expect(mine.texts == ["a", "b!"])
        #expect(theirs.merge(mine.document).lostThere.isEmpty)
        #expect(mine.order[1] == id)
    }

    @Test func aLaterDeletionReportsTheLostEdit() {
        let mine = engine([text("a"), text("b")])
        let theirs = twin(mine)
        let id = mine.order[1]
        mine.insert("!", at: at(1, 1))
        theirs.remove(1..<2)
        #expect(mine.merge(theirs.document).lostHere == [id])
        #expect(mine.texts == ["a"])
    }

    @Test func reorderingAndEditingCombine() {
        let mine = engine([text("a"), text("b"), text("c")])
        let theirs = twin(mine)
        mine.move(0, to: 2)
        theirs.insert("!", at: at(0, 1))
        mine.merge(theirs.document)
        theirs.merge(mine.document)
        #expect(mine.texts == ["b", "c", "a!"])
        #expect(theirs.document == mine.document)
    }

    @Test func paragraphsAddedInTheSamePlaceStayTogether() {
        let mine = engine([text("début"), text("fin")])
        let theirs = twin(mine)
        for index in 0..<3 {
            mine.insert([text(StyledText("a\(index)"))], at: 1 + index)
            theirs.insert([text(StyledText("b\(index)"))], at: 1 + index)
        }
        mine.merge(theirs.document)
        let middle = Array(mine.texts.dropFirst().dropLast())
        #expect(middle == ["a0", "a1", "a2", "b0", "b1", "b2"] || middle == ["b0", "b1", "b2", "a0", "a1", "a2"])
    }

    @Test func documentSettingsMerge() {
        let mine = engine()
        let theirs = twin(mine)
        mine.setTitle("Ici")
        mine.setFont(.georgia)
        theirs.setTitle("Là")
        theirs.setFormat(.a5)
        theirs.setTrashed(Date(timeIntervalSince1970: 5))
        mine.merge(theirs.document)
        #expect(mine.document.title.value == "Là")
        #expect(mine.document.font.value == .georgia)
        #expect(mine.document.format.value == .a5)
        #expect(mine.document.trashed.value != nil)
    }

    @Test func anotherDocumentIsIgnored() {
        let mine = engine([text("a")])
        let other = engine([text("b")])
        #expect(!mine.merge(other.document).changed)
        #expect(mine.document.merged(with: other.document) == mine.document)
    }

    @Test func twoEmptyDocumentsShareTheirFirstParagraph() {
        let mine = engine()
        let theirs = twin(mine)
        mine.remove(0..<1)
        #expect(mine.contents == [text("")])
        mine.insert("a", at: at(0, 0))
        #expect(mine.document.liveOrder == [mine.document.anchorID])
        theirs.insert("b", at: at(0, 0))
        mine.merge(theirs.document)
        #expect(mine.texts == ["b"])
    }

    @Test func insertingNextToTheVirtualParagraphMakesItReal() {
        let engine = engine()
        engine.remove(0..<1)
        engine.insert([text("a")], at: 1)
        #expect(engine.document.liveOrder.count == 2)
    }

    @Test func aStaleClockNeverWritesInThePast() {
        let ahead = DocumentEngine(document: TextDocument(contents: [text("a")]), clock: HybridLogicalClock(node: node(1), physicalTime: { 9_000 }))
        ahead.insert("b", at: at(0, 1))
        let late = DocumentEngine(document: ahead.document, clock: HybridLogicalClock(node: node(2), physicalTime: { 1 }))
        late.insert("c", at: at(0, 2))
        #expect(ahead.merge(late.document).lostHere.isEmpty)
        #expect(ahead.texts == ["abc"])
    }

    @Test(arguments: 0..<8)
    func aThousandRandomEditsConverge(seed: UInt64) throws {
        var random = SeededGenerator(state: seed &* 0x9E37_79B9 &+ 11)
        let start = engine([text("Titre", .title), text("un"), text("deux"), .table(TableBlock(rowCount: 2, columnCount: 2)), text("trois")])
        var copies = [start, twin(start, time: 1_000)]
        var mailbox: [[TextDocument]] = [[], []]
        for step in 0..<1_000 {
            let index = Int.random(in: 0...1, using: &random)
            mutate(copies[index], step: step, random: &random)
            if Int.random(in: 0..<6, using: &random) == 0 {
                mailbox[1 - index].append(copies[index].document)
            }
            if Int.random(in: 0..<9, using: &random) == 0, !mailbox[index].isEmpty {
                let letter = mailbox[index].remove(at: Int.random(in: 0..<mailbox[index].count, using: &random))
                let data = try JSONEncoder().encode(letter)
                try copies[index].merge(JSONDecoder().decode(TextDocument.self, from: data))
            }
            if Int.random(in: 0..<120, using: &random) == 0 {
                copies[index] = DocumentEngine(document: copies[index].document, clock: HybridLogicalClock(node: node(UInt8(index + 1)), physicalTime: { 1_000 }))
            }
        }
        for index in 0...1 {
            for letter in mailbox[index].shuffled(using: &random) {
                copies[index].merge(letter)
            }
        }
        let first = copies[0].document
        copies[0].merge(copies[1].document)
        copies[1].merge(first)
        #expect(copies[0].document == copies[1].document)
        #expect(copies[0].order == copies[1].order)
        #expect(copies[0].order.count > 1)
        #expect(Set(copies[0].order).count == copies[0].order.count)
        let keys = copies[0].order.map { copies[0].key(of: $0) }
        #expect(keys == keys.sorted())
    }

    func mutate(_ engine: DocumentEngine, step: Int, random: inout SeededGenerator) {
        func position() -> DocumentPosition {
            let block = Int.random(in: 0..<engine.order.count, using: &random)
            return at(block, Int.random(in: 0...engine.content(at: block).displayLength, using: &random))
        }
        let caret = position()
        switch Int.random(in: 0..<16, using: &random) {
        case 0..<5:
            engine.insert(StyledText("m\(step) "), at: caret)
        case 5..<8:
            engine.split(at: caret)
        case 8:
            engine.delete(DocumentRange(caret, position()))
        case 9:
            engine.insert([text(StyledText("collé \(step)"), .bullet), .divider, text("suite")], at: caret)
        case 10:
            engine.move(caret.block, to: Int.random(in: 0..<engine.order.count, using: &random))
        case 11:
            engine.format(DocumentRange(caret, position())) { $0.traits.formSymmetricDifference(.bold) }
        case 12:
            engine.setTitle("Titre \(step)")
        case 13:
            let edit = engine.record { engine.delete(DocumentRange(caret, position())) }
            engine.revert(edit)
        case 14:
            engine.insertObject(.table(TableBlock(rowCount: 1, columnCount: 2)), at: caret)
        default:
            engine.updateTextBlocks(DocumentRange(caret)) { $0.become(.quote) }
        }
    }
}

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
