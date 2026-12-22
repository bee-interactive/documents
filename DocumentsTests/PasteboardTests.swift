import AppKit
import DocCore
import Testing

@MainActor
struct PasteboardTests {
    let board = Self.board()

    static func board() -> NSPasteboard {
        NSPasteboard(name: NSPasteboard.Name("documents-\(UUID().uuidString)"))
    }

    func put(_ values: [(NSPasteboard.PasteboardType, String)]) {
        board.clearContents()
        for (type, value) in values {
            board.setString(value, forType: type)
        }
    }

    @Test
    func copyingGivesNewIdentifiersAndEveryFormat() throws {
        let harness = EditorHarness([.block(.title, "Titre"), .block(.bullet, "Un"), .block(.bullet, "Deux")])
        harness.select(0, 0, to: (2, 4))
        harness.controller.copySelection(to: board)
        #expect(board.string(forType: .string) == "Titre\n• Un\n• Deux")
        #expect(board.string(forType: .html)?.contains("<h1") == true)
        #expect(board.data(forType: .rtf) != nil)
        let before = Set(harness.ids)
        harness.select(2, 4)
        harness.controller.insertBreak()
        harness.controller.paste(from: board)
        #expect(harness.texts == ["Titre", "Un", "Deux", "Titre", "Un", "Deux"])
        #expect(harness.kinds.suffix(3) == [.title, .bullet, .bullet])
        #expect(Set(harness.ids).count == 6)
        #expect(before.isSubset(of: Set(harness.ids)))
        #expect(harness.mismatch == nil)
    }

    @Test
    func cuttingRemovesAndPastingBringsBack() {
        let harness = EditorHarness([.body("Bonjour à tous")])
        harness.select(0, 7, to: (0, 14))
        harness.controller.cutSelection(to: board)
        #expect(harness.texts == ["Bonjour"])
        harness.select(0, 0)
        harness.controller.paste(from: board)
        #expect(harness.texts == [" à tousBonjour"])
        harness.controller.cutSelection(to: board)
        #expect(harness.texts == [" à tousBonjour"])
        harness.undo()
        harness.undo()
        #expect(harness.texts == ["Bonjour à tous"])
    }

    @Test
    func pastingFromTheWebKeepsStructureAndDropsLooks() throws {
        let harness = EditorHarness()
        put([(.html, """
        <h1 style="font-family:Comic Sans MS;font-size:40px;background:yellow">Titre</h1>
        <p style="color:red">Un <b>mot</b> et <i>un autre</i>, <a href="https://example.ch/">ici</a>.</p>
        <ol><li>Premier<ul><li>Dedans</li></ul></li></ol>
        """), (.string, "Titre")])
        harness.controller.paste(from: board)
        #expect(harness.texts == ["Titre", "Un mot et un autre, ici.", "Premier", "Dedans"])
        #expect(harness.kinds == [.title, .body, .numbered, .bullet])
        let content = try #require(harness.controller.engine.content(at: 1).textBlock?.content)
        #expect(content.style(at: 3).traits == .bold)
        #expect(content.style(at: 10).traits == .italic)
        #expect(content.style(at: 20).link == "https://example.ch/")
        #expect(content.style(at: 0) == .plain)
        #expect(harness.mismatch == nil)
    }

    @Test
    func pastingFromGoogleDocsIsNotAllBold() throws {
        let harness = EditorHarness()
        put([(.html, """
        <meta charset='utf-8'><b style="font-weight:normal;" id="docs-internal-guid-1"><p dir="ltr"><span style="font-size:11pt;font-family:Arial;font-weight:400;">Simple </span><span style="font-weight:700;">gras</span></p></b>
        """)])
        harness.controller.paste(from: board)
        let content = try #require(harness.controller.engine.content(at: 0).textBlock?.content)
        #expect(content.text == "Simple gras")
        #expect(content.style(at: 0).traits.isEmpty)
        #expect(content.style(at: 8).traits == .bold)
    }

    @Test
    func aTableFromASpreadsheetBecomesATable() throws {
        let harness = EditorHarness()
        put([(.html, "<meta charset=\"utf-8\"><table><tr><td style=\"font-weight:bold;background-color:#EEEEEE\">Poste</td><td>Montant</td></tr><tr><td>Hôtel</td><td style=\"text-align:right\">612.00</td></tr></table>"), (.string, "Poste\tMontant\nHôtel\t612.00")])
        harness.controller.paste(from: board)
        let table = try #require(harness.controller.engine.content(at: 0).tableBlock)
        #expect(table.rowCount == 2)
        #expect(table.columnCount == 2)
        #expect(table[CellPosition(row: 1, column: 1)].content.text == "612.00")
        #expect(table[CellPosition(row: 1, column: 1)].alignment == .right)
        #expect(harness.controller.engine.contents.count == 2)
        #expect(harness.selection.start.block == 1)
        #expect(harness.mismatch == nil)
    }

    @Test
    func pastingWithoutStyleKeepsOnlyTheText() throws {
        let harness = EditorHarness([.block(.heading, "Voir ")])
        harness.select(0, 5)
        put([(.html, "<p><b>gras</b></p>"), (.string, "gras")])
        harness.controller.paste(from: board, plain: true)
        #expect(harness.texts == ["Voir gras"])
        #expect(harness.kinds == [.heading])
        #expect(harness.controller.engine.content(at: 0).textBlock?.content.style(at: 6) == .plain)
        board.clearContents()
        harness.controller.paste(from: board, plain: true)
        harness.controller.paste(from: board)
        #expect(harness.texts == ["Voir gras"])
    }

    @Test
    func richTextFromPagesKeepsItsStructure() throws {
        let source = NSMutableAttributedString()
        let big = NSFont(name: "Helvetica Neue Bold", size: 24) ?? .boldSystemFont(ofSize: 24)
        let body = NSFont(name: "Helvetica Neue", size: 11) ?? .systemFont(ofSize: 11)
        let bold = NSFont(name: "Helvetica Neue Bold", size: 11) ?? .boldSystemFont(ofSize: 11)
        let centered = NSMutableParagraphStyle()
        centered.alignment = .center
        source.append(NSAttributedString(string: "Titre\n", attributes: [.font: big]))
        source.append(NSAttributedString(string: "Du texte assez long pour compter et ", attributes: [.font: body, .paragraphStyle: centered]))
        source.append(NSAttributedString(string: "gras", attributes: [.font: bold, .paragraphStyle: centered]))
        source.append(NSAttributedString(string: " barré", attributes: [.font: body, .paragraphStyle: centered, .strikethroughStyle: 1, .underlineStyle: 1]))
        source.append(NSAttributedString(string: " lien\n", attributes: [.font: body, .paragraphStyle: centered, .link: URL(string: "https://example.ch/")!]))
        let list = NSMutableParagraphStyle()
        list.textLists = [NSTextList(markerFormat: .decimal, options: 0)]
        source.append(NSAttributedString(string: "\t1.\tPremier\n", attributes: [.font: body, .paragraphStyle: list]))
        let data = try #require(source.rtf(from: NSRange(location: 0, length: source.length)))
        board.clearContents()
        board.setData(data, forType: .rtf)
        let harness = EditorHarness()
        harness.controller.paste(from: board)
        #expect(harness.kinds == [.title, .body, .numbered])
        #expect(harness.texts == ["Titre", "Du texte assez long pour compter et gras barré lien", "Premier"])
        let block = try #require(harness.controller.engine.content(at: 1).textBlock)
        #expect(block.alignment == .center)
        #expect(block.content.style(at: 37).traits == .bold)
        #expect(block.content.style(at: 42).traits == [.underline, .strikethrough])
        #expect(block.content.style(at: 48).link == "https://example.ch/")
    }

    @Test
    func richTextGoesBackAndForth() throws {
        var table = TableBlock(rowCount: 2, columnCount: 2)
        table[CellPosition(row: 0, column: 0)].content = "Jour"
        table[CellPosition(row: 1, column: 1)].content = "Nyon"
        let blocks: [BlockContent] = [
            .block(.title, "Titre"), .body("Texte normal du document, un peu long."), .block(.bullet, "Puce"),
            .block(.numbered, "Un"), .text(TextBlock(.checkbox, "Fait", isChecked: true)), .block(.checkbox, "À faire"), .table(table), .divider,
        ]
        let data = try #require(RichText.data(for: blocks, font: .helveticaNeue))
        let read = try #require(RichText.read(data))
        #expect(read.contents.compactMap(\.tableBlock).first?[CellPosition(row: 1, column: 1)].content.text == "Nyon")
        let texts = read.contents.compactMap { $0.textBlock?.content.text }
        #expect(texts == ["Titre", "Texte normal du document, un peu long.", "• Puce", "1. Un", "☑ Fait", "☐ À faire"])
        #expect(RichText.data(for: [.divider], font: .georgia) == nil)
        #expect(RichText.read(Data("rien".utf8)) == nil)
    }

    @Test
    func imagesArePastedAndCopied() throws {
        let harness = EditorHarness([.body("Avant")])
        harness.select(0, 5)
        board.clearContents()
        board.setData(Picture.png(), forType: .png)
        harness.controller.paste(from: board)
        let image = try #require(harness.controller.engine.content(at: 1).imageBlock)
        #expect(harness.controller.images.data(for: image.image) == Picture.png())
        #expect(harness.kinds.count == 3)
        #expect(harness.mismatch == nil)
        harness.select(1, 0, to: (1, 1))
        harness.controller.copySelection(to: board)
        #expect(board.data(forType: .png) == Picture.png())
        harness.select(2, 0)
        harness.controller.paste(from: board)
        #expect(harness.controller.engine.contents.compactMap(\.imageBlock).count == 2)
        #expect(harness.mismatch == nil)
    }

    @Test
    func imageFilesAreInsertedWithTheirName() throws {
        let folder = try Folder()
        let file = try folder.write(Picture.png(), "Plage.png")
        let other = try folder.write("texte", "note.txt")
        board.clearContents()
        board.writeObjects([file as NSURL, other as NSURL])
        let harness = EditorHarness()
        harness.controller.paste(from: board)
        #expect(harness.controller.engine.content(at: 0).imageBlock?.name == "Plage")
        #expect(harness.controller.engine.contents.compactMap(\.imageBlock).count == 1)
    }
}
