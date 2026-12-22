import DocCore
import Foundation
import Testing
@testable import DocAgent

func makeEngine(_ contents: BlockContent...) -> DocumentEngine {
    var clock = HybridLogicalClock(node: UUID())
    return DocumentEngine(document: TextDocument(contents: contents, stamp: clock.tick()), clock: clock)
}

extension BlockContent {
    static func body(_ text: String) -> BlockContent {
        .text(TextBlock(.body, StyledText(text)))
    }

    static func block(_ kind: TextKind, _ text: StyledText, level: Int = 0, start: Int? = nil) -> BlockContent {
        .text(TextBlock(kind, text, level: level, start: start))
    }
}

struct AgentTextTests {
    let red = TextColor.inks[1]
    let image = BlockContent.image(ImageBlock(image: ImageID(), width: 10, height: 10, name: "Plan"))

    func texts(_ engine: DocumentEngine) -> [String] {
        engine.contents.map(\.displayText)
    }

    func read(_ markdown: String) -> [BlockContent] {
        AgentMarkdown.read(markdown).contents
    }

    @Test func fieldsSurviveTheRoundTrip() throws {
        let text = "Contrat " + StyledText.placeholder("Nom du contrat", .bold) + " signé"
        let markdown = AgentMarkdown.text(for: .block(.body, text))
        #expect(markdown == "Contrat **{{Nom du contrat}}** signé")
        #expect(read(markdown) == [.block(.body, text)])
        #expect(read("{{ Lieu }}, {{ }}")[0].textBlock?.content == .placeholder("Lieu") + ", {{ }}")
        let table = BlockContent.table(TableBlock(rows: [[TableCell("A"), TableCell(.placeholder("Prix"))], [TableCell("b"), TableCell("c")]]))
        #expect(AgentMarkdown.text(for: table) == "| A | {{Prix}} |\n| --- | --- |\n| b | c |")
        #expect(read(AgentMarkdown.text(for: table)) == [table])
    }

    @Test func everyKindOfBlockIsWritten() {
        #expect(AgentMarkdown.text(for: .block(.numbered, "a", level: 1), number: 3) == "    3. a")
        #expect(AgentMarkdown.text(for: image) == "![Plan]")
        #expect(AgentMarkdown.text(for: .divider) == "---")
        #expect(read(AgentMarkdown.text(for: .pageBreak)) == [.pageBreak])
        #expect(AgentMarkdown.text(for: .body("")).isEmpty)
    }

    @Test func typographyIsApplied() {
        let imported = AgentMarkdown.read("L'offre \"A\" de {{l'agence}}\n\n---", typographic: true)
        #expect(imported.contents[0].displayText == "L’offre «\u{A0}A\u{A0}» de l'agence")
        #expect(read("L'offre")[0].displayText == "L'offre")
    }

    @Test func listLevelsAreReadFromTheIndentation() {
        #expect(AgentMarkdown.level(of: "- a") == 0)
        #expect(AgentMarkdown.level(of: "\n    - a") == 1)
        #expect(AgentMarkdown.level(of: "\t\t1. a") == 2)
        #expect(AgentMarkdown.level(of: "  - a") == 1)
        #expect(AgentMarkdown.level(of: String(repeating: " ", count: 40) + "- a") == 3)
        #expect(AgentMarkdown.level(of: "    a") == 0)
        #expect(AgentMarkdown.level(of: "") == 0)
    }

    @Test func contentIsPlaced() {
        let engine = makeEngine(.text(TextBlock()))
        let ids = engine.place(read("# Titre\n\nTexte"), at: 1)
        #expect(texts(engine) == ["Titre", "Texte"])
        #expect(engine.order == ids)
        engine.place(read("Milieu"), at: 1)
        engine.place(read("Début"), at: 0)
        #expect(texts(engine) == ["Début", "Titre", "Milieu", "Texte"])
        #expect(engine.place([], at: 0).isEmpty)
    }

    @Test func insertedNumbersContinueTheList() {
        let engine = makeEngine(.block(.numbered, "un"), .block(.numbered, "trois"))
        engine.place(read("2. deux"), at: 1)
        #expect(Numbering.numbers(for: engine.contents) == [1, 2, 3])
        engine.place(read("- sous"), at: 1, level: 1)
        #expect(engine.content(at: 1).textBlock?.level == 1)
        engine.place(read("5. cinq"), at: 0)
        #expect(engine.content(at: 0).textBlock?.start == 5)
    }

    @Test func rewritingKeepsWhatMarkdownCannotSay() {
        var old = TextBlock(.body, StyledText("Prix ferme", style: InlineStyle(color: red)), alignment: .right, indent: 12, spaceBefore: 9, isSubject: true)
        let engine = makeEngine(.text(old), .body("fin"))
        let ids = engine.rewrite(engine.order[0], with: read("Prix **net**\n\nSuite"))
        old.content = StyledText("Prix ", style: InlineStyle(color: red)) + StyledText("net", style: InlineStyle(.bold, color: red))
        #expect(engine.contents == [.text(old), .body("Suite"), .body("fin")])
        #expect(Array(engine.order.prefix(2)) == ids)
        #expect(engine.rewrite(BlockID(), with: read("a")).isEmpty)
        #expect(engine.rewrite(ids[0], with: []).isEmpty)
    }

    @Test func rewritingKeepsTheListLevelAndNumber() {
        let engine = makeEngine(.block(.numbered, "a", level: 1, start: 4), .block(.bullet, "b", level: 2), .block(.checkbox, "c"))
        engine.rewrite(engine.order[0], with: read("4. aa\n5. ab"))
        #expect(engine.content(at: 0) == .block(.numbered, "aa", level: 1, start: 4))
        #expect(engine.content(at: 1) == .block(.numbered, "ab", level: 1))
        engine.rewrite(engine.order[2], with: read("bb"))
        #expect(engine.content(at: 2) == .body("bb"))
        engine.rewrite(engine.order[3], with: read("- [x] c"), level: 1)
        #expect(engine.content(at: 3) == .text(TextBlock(.checkbox, "c", level: 1, isChecked: true)))
        engine.rewrite(engine.order[2], with: read("7. sept"))
        #expect(engine.content(at: 2) == .block(.numbered, "sept", start: 7))
    }

    @Test func rewritingATableKeepsItsWidthsAndColors() {
        let rows = [[TableCell("A"), TableCell("B")], [TableCell(StyledText("x", style: InlineStyle(color: red))), TableCell("y")]]
        let engine = makeEngine(.table(TableBlock(rows: rows, widths: [0.25, 0.75])))
        engine.rewrite(engine.order[0], with: read("| A | B |\n| --- | ---: |\n| x | z |\n| n | m |"))
        let table = engine.content(at: 0).tableBlock
        #expect(table?.widths == [0.25, 0.75])
        #expect(table?.rows[1][0] == rows[1][0])
        #expect(table?.rows.map { $0.map(\.content.text) } == [["A", "B"], ["x", "z"], ["n", "m"]])
        #expect(table?.rows[1][1].alignment == .right)
        engine.rewrite(engine.order[0], with: read("| A | B | C |\n| --- | --- | --- |\n| x | y | z |"))
        #expect(engine.content(at: 0).tableBlock?.widths.count == 3)
        engine.rewrite(engine.order[0], with: read("Texte"))
        #expect(engine.contents == [.body("Texte")])
    }

    @Test func colorsStayOnTheTextThatDidNotChange() {
        let old = "un " + StyledText("deux", style: InlineStyle(color: red)) + " trois " + StyledText("quatre", style: InlineStyle(highlight: .yellow))
        #expect(StyledText("zéro, un deux trois quatre").inheritingColors(from: old).runs.map(\.style.color) == [nil, red, nil, nil])
        let middle = StyledText("un deux et trois quatre").inheritingColors(from: old)
        #expect(middle.text(in: middle.runs[1].range) == "deux")
        #expect(middle.runs[1].style.color == red)
        #expect(middle.runs.last?.style.highlight == .yellow)
        let inside = StyledText("un de-ux trois quatre").inheritingColors(from: old)
        #expect(inside.text(in: inside.runs[1].range) == "de-ux")
        #expect(StyledText("rien").inheritingColors(from: "") == "rien")
        #expect(StyledText("").inheritingColors(from: old) == "")
        let own = StyledText("deux", style: InlineStyle(color: .blue)).inheritingColors(from: StyledText("deux", style: InlineStyle(color: red)))
        #expect(own.style(at: 0).color == .blue)
    }

    @Test func colorsFollowTheirWordsThroughSeveralChanges() {
        let mark = StyledText("ferme", style: InlineStyle(.bold, color: red))
        func colored(_ new: StyledText, from old: StyledText) -> [String] {
            let result = new.inheritingColors(from: old)
            return result.runs.filter { $0.style.color == red }.map { result.text(in: $0.range) }
        }
        let old = "Voici notre « offre » " + mark + " :"
        #expect(colored("Voici notre offre " + StyledText("ferme", style: InlineStyle(.bold)) + " et définitive :", from: old) == ["ferme"])
        #expect(colored("Voilà une offre définitive, ici :", from: "Voici notre offre " + mark + ", là :") == ["définitive"])
        #expect(colored("Tarif net", from: StyledText("Prix", style: InlineStyle(color: red)) + " net") == ["Tarif"])
        #expect(colored("net", from: StyledText("Prix ", style: InlineStyle(color: red)) + "net").isEmpty)
        #expect(colored("a très ferme b", from: "a " + StyledText("ferme", style: InlineStyle(color: red)) + " b") == ["ferme"])
        #expect(colored("a un très deux b", from: "a " + StyledText("un deux", style: InlineStyle(color: red)) + " b") == ["un très deux"])
        #expect(colored("L’été ferme, oui", from: "L'été " + mark) == ["ferme"])
    }

    @Test func aLongRewriteOnlyKeepsTheColorsAround() {
        func words(_ prefix: String) -> StyledText {
            StyledText((0..<600).map { "\(prefix)\($0)" }.joined(separator: " "))
        }
        let edge = StyledText("début", style: InlineStyle(color: red))
        let result = (StyledText("début ") + words("n")).inheritingColors(from: edge + " " + words("a"))
        #expect(result.runs.map(\.style.color) == [red, nil])
        #expect(result.text(in: result.runs[0].range) == "début")
    }

    @Test func twoSpellingsOfAFieldGiveOneValue() {
        let engine = makeEngine(.block(.body, .placeholder("Client")))
        engine.fill(["client": "b", "Client": "a"])
        #expect(texts(engine) == ["a"])
    }

    @Test func blocksAreRemovedAndMoved() {
        let engine = makeEngine(.body("a"), .body("b"), .body("c"), .body("d"))
        let ids = engine.order
        engine.move([ids[3], ids[0]], beside: ids[1], after: true)
        #expect(texts(engine) == ["b", "d", "a", "c"])
        engine.move([ids[1], ids[2]], beside: ids[0], after: false)
        #expect(texts(engine) == ["d", "b", "c", "a"])
        engine.move([ids[0]], beside: ids[3], after: false)
        #expect(texts(engine) == ["a", "d", "b", "c"])
        engine.move([BlockID(), ids[2]], beside: ids[3], after: true)
        #expect(texts(engine) == ["a", "d", "c", "b"])
        engine.remove([ids[0], ids[2], ids[0], BlockID()])
        #expect(texts(engine) == ["d", "b"])
        engine.remove([ids[1], ids[3]])
        #expect(engine.contents == [.text(TextBlock())])
    }

    @Test func textIsReplacedWithItsStyle() {
        let bold = "L’" + StyledText("offre", style: InlineStyle(.bold)) + " de mai, l’offre"
        let table = BlockContent.table(TableBlock(rows: [[TableCell("offre"), TableCell("mai")]]))
        let engine = makeEngine(.block(.body, bold), table, image)
        #expect(engine.replaceText("offre", with: "proposition", in: engine.order) == 3)
        #expect(texts(engine).prefix(2) == ["L’proposition de mai, l’proposition", "proposition\nmai"])
        #expect(engine.content(at: 0).textBlock?.content.style(at: 3).traits == .bold)
        #expect(engine.replaceText("l'proposition", with: "l'avis \"A\"\nB", in: [engine.order[0]], typographic: true) == 1)
        #expect(texts(engine)[0] == "L’proposition de mai, l’avis «\u{A0}A\u{A0}»\u{2028}B")
        #expect(engine.replaceText("A »\nB", with: "", in: engine.order) == 1)
        #expect(engine.occurrences(of: "Proposition", in: engine.order).isEmpty)
        #expect(engine.occurrences(of: "proposition\nmai", in: engine.order).isEmpty)
        #expect(engine.occurrences(of: "", in: engine.order).isEmpty)
    }

    @Test func aLetterIsFilled() {
        let sender = Sender(name: "Ada Morel", address: "Rue du Lac 1", city: "1800 Vevey")
        let engine = makeEngine(.text(TextBlock()))
        engine.replaceContents(with: LetterTemplate.professional.letter(sender: sender).blocks)
        #expect(engine.fields == ["Entreprise", "Nom du destinataire", "Rue et numéro", "NPA et localité", "Objet de la lettre", "Votre message"])
        engine.fill([
            "entreprise": "Garage SA", "Nom du destinataire": "", "rue et numero": "Quai 12", "NPA et localité": "1800 Vevey\n",
            "Objet de la lettre": "Offre *n° 3*", "Votre message": "Premier.\n\nDeuxième.\n\n- a\n- b", "Inconnu": "x",
        ])
        #expect(engine.fields.isEmpty)
        #expect(texts(engine)[1] == "Garage SA\u{2028}Quai 12\u{2028}1800 Vevey")
        let subject = engine.contents.compactMap(\.textBlock).first(where: \.isSubject)
        #expect(subject?.content == StyledText("Offre ", style: InlineStyle(.bold)) + StyledText("n° 3", style: InlineStyle([.bold, .italic])))
        let index = texts(engine).firstIndex(of: "Premier.")!
        #expect(texts(engine)[index + 1...index + 3] == ["Deuxième.", "a", "b"])
        #expect(engine.content(at: index + 1).textBlock?.spaceBefore == 3)
        #expect(engine.content(at: index + 2).textBlock?.kind == .bullet)
        #expect(TextDocument.automaticTitle(for: engine.contents) == "Offre n° 3")
    }

    @Test func aFieldPresentTwiceIsFilledTwice() {
        let table = BlockContent.table(TableBlock(rows: [[TableCell("Client"), TableCell(.placeholder("Client"))]]))
        let engine = makeEngine(.block(.body, "Pour " + .placeholder("Client") + "."), table)
        #expect(engine.fields == ["Client"])
        engine.fill(["Client": "l'EPFL\nVaud"], typographic: true)
        #expect(texts(engine) == ["Pour l’EPFL\u{2028}Vaud.", "Client\nl’EPFL\u{2028}Vaud"])
    }

    @Test func oddValuesStayText() {
        let engine = makeEngine(.block(.body, "Le " + .placeholder("Jour") + " à midi"), .block(.body, .placeholder("Rue")), .block(.body, .placeholder("Nombre")))
        engine.fill(["Jour": "31. janvier\nou l'après-midi", "Rue": "12. rue", "Nombre": "3"], typographic: true)
        #expect(texts(engine) == ["Le 31. janvier\u{2028}ou l’après-midi à midi", "12. rue", "3"])
        #expect(engine.contents.allSatisfy { $0.textBlock?.kind == .body })
    }

    @Test func anEmptyValueRemovesTheField() {
        let lines = StyledText.joined([.placeholder("A"), "b", .placeholder("C")], separator: StyledText.lineBreak)
        let table = BlockContent.table(TableBlock(rows: [[TableCell(.placeholder("A"))]]))
        let engine = makeEngine(.block(.body, lines), .block(.body, "x" + .placeholder("A") + "y"), .block(.body, .placeholder("C")), table)
        engine.fill(["A": "", "C": " "])
        #expect(texts(engine) == ["b", "xy", "", ""])
    }
}
