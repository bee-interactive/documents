import Foundation
import Testing
@testable import DocCore

struct TextDocumentTests {
    @Test func anEmptyDocumentHoldsOneParagraph() {
        let document = TextDocument()
        #expect(document.contents == [text("")])
        #expect(document.liveOrder == [document.anchorID])
        #expect(document.displayTitle.isEmpty)
    }

    @Test func theTitleFollowsTheFirstLineUntilItIsChosen() {
        let engine = engine([text("  "), text("Première ligne\u{2028}suite"), text("Autre")])
        #expect(engine.document.displayTitle == "Première ligne")
        engine.setTitle("Mon titre")
        #expect(engine.document.displayTitle == "Mon titre")
    }

    @Test func aSubjectWinsOverTheFirstLine() {
        var contents = [text("Claire Monnier"), .text(TextBlock(.body, .placeholder("Objet"), isSubject: true)), .divider]
        #expect(TextDocument.automaticTitle(for: contents).isEmpty)
        contents[1] = .text(TextBlock(.body, "Renouvellement", isSubject: true))
        #expect(TextDocument.titleSource(in: contents)?.index == 1)
        #expect(TextDocument.automaticTitle(for: contents) == "Renouvellement")
    }

    @Test func aLineStartingWithAnEmptyFieldIsNotATitle() {
        let contents = [BlockContent.text(TextBlock(.body, .placeholder("Lieu") + ", le 22 décembre 2026")), text("Chère Madame,")]
        #expect(TextDocument.titleSource(in: contents)?.index == 1)
    }

    @Test func longTitlesStopAtAWord() {
        let long = String(repeating: "mot ", count: 40)
        #expect(TextDocument.shortened(long).count <= TextDocument.titleLimit)
        #expect(TextDocument.shortened(long).hasSuffix("mot"))
        #expect(TextDocument.shortened(String(repeating: "a", count: 200)).count == TextDocument.titleLimit)
    }

    @Test func duplicatesShareNoIdentifier() {
        let image = ImageID()
        let document = TextDocument(title: "A", contents: [text("un"), .image(ImageBlock(image: image, width: 1, height: 1))])
        var clock = HybridLogicalClock(node: node(3))
        let copy = document.duplicate(title: "A 2", clock: &clock)
        #expect(copy.contents == document.contents)
        #expect(copy.images == [image])
        #expect(copy.id != document.id)
        #expect(Set(copy.blocks.keys).isDisjoint(with: document.blocks.keys))
    }

    @Test func codingRoundTrips() throws {
        let engine = engine([text("un"), .divider])
        engine.setTitle("Titre")
        engine.setFont(.georgia)
        engine.remove(1..<2)
        let data = try JSONEncoder().encode(engine.document)
        #expect(try JSONDecoder().decode(TextDocument.self, from: data) == engine.document)
    }
}
