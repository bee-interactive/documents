import Foundation
import Testing
@testable import DocCore

struct WordTests {
    static let picture = ImageID()

    static let contents: [BlockContent] = [
        text("Rapport & suite", .title),
        text("Résumé", .subtitle),
        text("Section", .heading),
        .text(TextBlock(.body, StyledText("Gras italique lien < fin", spans: [
            StyleSpan(start: 0, length: 4, style: bold),
            StyleSpan(start: 5, length: 8, style: InlineStyle([.italic, .underline])),
            StyleSpan(start: 14, length: 4, style: InlineStyle(link: "https://example.ch/a?b=1&c=2")),
            StyleSpan(start: 19, length: 1, style: InlineStyle(.strikethrough, color: TextColor(rgb: 0xD93B30), highlight: .yellow)),
        ]), alignment: .center)),
        .text(TextBlock(.body, "Retrait\u{2028}deuxième ligne\taprès", alignment: .right, indent: 263.6, spaceBefore: 30)),
        text("Une citation", .quote),
        text("a", .bullet),
        .text(TextBlock(.bullet, "b", level: 2)),
        text("un", .numbered),
        text("deux", .numbered),
        .text(TextBlock(.numbered, "sous", level: 1)),
        text("trois", .numbered),
        text("Texte"),
        text("recommence", .numbered),
        .text(TextBlock(.numbered, "neuf", start: 9)),
        .text(TextBlock(.checkbox, "fait", isChecked: true)),
        .text(TextBlock(.checkbox, "à faire", level: 1)),
        .table(TableBlock(rows: [[TableCell("Date"), TableCell("Prix")], [TableCell(StyledText("mai", style: bold)), TableCell("12\u{2028}13", alignment: .right)]], widths: [0.25, 0.75])),
        .divider,
        .image(ImageBlock(image: picture, width: 120, height: 60, alignment: .center, name: "Une photo")),
        .pageBreak,
        text(""),
        text("Fin"),
    ]

    func export(_ contents: [BlockContent], format: PageFormat = .a4, font: DocumentFont = .helveticaNeue, numbersPages: Bool = false) -> Data {
        WordWriter.data(for: TextDocument(title: "Rapport", format: format, font: font, contents: contents), numbersPages: numbersPages) { $0 == Self.picture ? pixel : nil }
    }

    func rounded(_ contents: [BlockContent], picture: ImageID) -> [BlockContent] {
        contents.map { content in
            switch content {
            case var .text(block):
                block.indent = (block.indent * 10).rounded() / 10
                return .text(block)
            case let .table(table):
                return .table(TableBlock(rows: table.rows, widths: table.widths.map { ($0 * 100).rounded() }))
            case var .image(image):
                image.image = picture
                return .image(image)
            default:
                return content
            }
        }
    }

    @Test func everythingSurvivesARoundTrip() throws {
        let result = try WordReader.read(export(Self.contents, format: .a5, font: .georgia))
        #expect(result.format == .a5)
        #expect(result.font == .georgia)
        #expect(result.omissions.isEmpty)
        #expect(result.images.values.map(\.self) == [pixel])
        let expected = rounded(Self.contents, picture: Self.picture)
        let actual = rounded(result.contents, picture: Self.picture)
        #expect(actual.count == expected.count)
        for (left, right) in zip(actual, expected) {
            #expect(left == right)
        }
    }

    @Test func thePackageUsesRealWordStyles() throws {
        let archive = try ZipArchive(export(Self.contents, numbersPages: true))
        let body = try String(decoding: archive.contents(of: "word/document.xml") ?? Data(), as: UTF8.self)
        let styles = try String(decoding: archive.contents(of: "word/styles.xml") ?? Data(), as: UTF8.self)
        #expect(body.contains("<w:pStyle w:val=\"Titre1\"/>"))
        #expect(body.contains("<w:pgSz w:w=\"11906\" w:h=\"16838\"/>"))
        #expect(body.contains("w:footerReference"))
        #expect(styles.contains("<w:name w:val=\"heading 1\"/>"))
        #expect(styles.contains("Helvetica Neue"))
        for name in archive.entries.keys where name.hasSuffix(".xml") || name.hasSuffix(".rels") {
            let data = try #require(try archive.contents(of: name))
            #expect(throws: Never.self) { try XMLDocument(data: data) }
        }
        #expect(try ZipArchive(export([text("a")])).entries["word/footer1.xml"] == nil)
    }

    @Test func placeholdersAreNotExported() throws {
        let result = try WordReader.read(export([text("À " + .placeholder("Nom") + "!")]))
        #expect(result.contents == [text("À !")])
    }

    @Test func aMissingImageLeavesItsName() throws {
        let result = try WordReader.read(export([.image(ImageBlock(image: ImageID(), width: 1, height: 1, name: "Plan"))]))
        #expect(result.contents == [text("Plan")])
    }

    @Test func consecutiveTablesStaySeparate() throws {
        let table = BlockContent.table(TableBlock(rowCount: 1, columnCount: 1))
        #expect(try WordReader.read(export([table, table])).contents.compactMap(\.tableBlock).count == 2)
    }

    func document(_ body: String, parts: [String: String] = [:]) throws -> ImportedDocument {
        var zip = ZipWriter()
        zip.add("word/document.xml", "<w:document \(WordWriter.declarations(Array(WordWriter.namespaces.keys))) xmlns:v=\"urn:v\"><w:body>\(body)</w:body></w:document>")
        for (name, content) in parts {
            zip.add(name, content)
        }
        return try WordReader.read(zip.finish())
    }

    func part(_ root: String, _ content: String) -> String {
        "<w:\(root) \(WordWriter.declarations(["w", "r"]))>\(content)</w:\(root)>"
    }

    @Test func unknownStructuresBecomeText() throws {
        let result = try document("""
        <w:p><w:ins><w:r><w:t>ajouté</w:t></w:r></w:ins><w:del><w:r><w:delText>supprimé</w:delText></w:r></w:del></w:p>
        <w:sdt><w:sdtContent><w:p><w:r><w:t>contrôle</w:t></w:r></w:p></w:sdtContent></w:sdt>
        <w:p><w:r><w:pict><v:shape><v:textbox><w:txbxContent><w:p><w:r><w:t>zone</w:t></w:r></w:p></w:txbxContent></v:textbox></v:shape></w:pict></w:r></w:p>
        <w:p><w:r><w:fldChar w:fldCharType="begin"/></w:r><w:r><w:instrText>DATE</w:instrText></w:r><w:r><w:fldChar w:fldCharType="separate"/></w:r><w:r><w:t>12 mai</w:t></w:r><w:r><w:fldChar w:fldCharType="end"/></w:r></w:p>
        <w:p><mc:AlternateContent><mc:Choice><w:r><w:t>non</w:t></w:r></mc:Choice><mc:Fallback><w:r><w:t>repli</w:t></w:r></mc:Fallback></mc:AlternateContent></w:p>
        <mc:AlternateContent><mc:Choice><w:p><w:r><w:t>choix</w:t></w:r></w:p></mc:Choice></mc:AlternateContent>
        <w:p><w:r><w:t>a</w:t><w:noBreakHyphen/><w:sym w:char="F0B7"/><w:sym w:char="2713"/><w:cr/><w:t>b</w:t></w:r><w:r><w:rPr><w:vanish/></w:rPr><w:t>caché</w:t></w:r></w:p>
        <w:p><w:r><w:drawing/></w:r></w:p>
        <w:altChunk/>
        """)
        #expect(result.contents.map(\.displayText) == ["ajouté", "contrôle", "zone", "12 mai", "repli", "choix", "a\u{2011}•✓\u{2028}b", ""])
        #expect(result.omissions == ["contenu incorporé", "dessins", "symboles"])
    }

    @Test func headersNotesAndFootersAreKeptAsText() throws {
        let paragraph = { (text: String) in "<w:p><w:r><w:t>\(text)</w:t></w:r></w:p>" }
        let result = try document(paragraph("corps"), parts: [
            "word/header1.xml": part("hdr", paragraph("en-tête")),
            "word/footer1.xml": part("ftr", paragraph("pied")),
            "word/footer2.xml": part("ftr", "<w:p><w:r><w:instrText>PAGE</w:instrText><w:t>1</w:t></w:r></w:p>"),
            "word/footer3.xml": part("ftr", "<w:p/>"),
            "word/footnotes.xml": part("footnotes", "<w:footnote w:type=\"separator\">\(paragraph("x"))</w:footnote><w:footnote>\(paragraph("note"))</w:footnote>"),
        ])
        #expect(result.contents.map(\.displayText) == ["en-tête", "corps", "pied", "note"])
    }

    @Test func stylesListsAndSectionsAreUnderstood() throws {
        let styles = part("styles", """
        <w:style w:type="paragraph" w:styleId="A"><w:name w:val="Titre 1"/></w:style>
        <w:style w:type="paragraph" w:styleId="B"><w:name w:val="Maison"/><w:basedOn w:val="A"/></w:style>
        <w:style w:type="paragraph" w:styleId="C"><w:name w:val="Fort"/><w:rPr><w:b/><w:i w:val="0"/></w:rPr></w:style>
        <w:style w:type="paragraph" w:styleId="D"><w:name w:val="Plan"/><w:pPr><w:outlineLvl w:val="1"/></w:pPr></w:style>
        <w:style w:type="paragraph" w:styleId="E"><w:name w:val="Subtitle"/></w:style>
        <w:style w:type="paragraph" w:styleId="F"><w:name w:val="Title"/></w:style>
        <w:style w:type="paragraph" w:styleId="G"><w:name w:val="Liste"/><w:pPr><w:numPr><w:numId w:val="4"/></w:numPr></w:pPr></w:style>
        <w:style w:type="paragraph"/>
        """)
        let numbering = part("numbering", """
        <w:abstractNum w:abstractNumId="1"><w:lvl w:ilvl="0"><w:start w:val="3"/><w:numFmt w:val="decimal"/></w:lvl><w:lvl w:ilvl="1"><w:numFmt w:val="none"/></w:lvl></w:abstractNum>
        <w:num w:numId="4"><w:abstractNumId w:val="1"/></w:num><w:num/>
        """)
        let styled = { (id: String) in "<w:p><w:pPr><w:pStyle w:val=\"\(id)\"/></w:pPr><w:r><w:t>\(id)</w:t></w:r></w:p>" }
        let result = try document(["B", "C", "D", "E", "F", "G", "G"].map(styled).joined() + """
        <w:p><w:pPr><w:numPr><w:ilvl w:val="1"/><w:numId w:val="4"/></w:numPr></w:pPr><w:r><w:t>sans</w:t></w:r></w:p>
        <w:p><w:pPr><w:outlineLvl w:val="0"/><w:pageBreakBefore/><w:sectPr/></w:pPr><w:r><w:rPr><w:highlight w:val="cyan"/></w:rPr><w:t>H</w:t></w:r></w:p>
        <w:p><w:r><w:t>avant</w:t><w:br w:type="page"/><w:t>après</w:t></w:r></w:p>
        """, parts: ["word/styles.xml": styles, "word/numbering.xml": numbering])
        #expect(result.contents.map { $0.textBlock?.kind } == [.title, .body, .subtitle, .subtitle, .title, .numbered, .numbered, .body, nil, .title, nil, .body, nil, .body])
        #expect(result.contents[1].textBlock?.content.style(at: 0) == bold)
        #expect(result.contents[5].textBlock?.start == 3)
        #expect(result.contents[6].textBlock?.start == nil)
        #expect(result.contents[9].textBlock?.content.style(at: 0).highlight == .blue)
    }

    @Test func tablesKeepTheirCells() throws {
        let cell = { (text: String, properties: String) in "<w:tc>\(properties)<w:p><w:r><w:t>\(text)</w:t></w:r></w:p></w:tc>" }
        let nested = "<w:tc><w:p><w:r><w:t>x</w:t></w:r></w:p><w:tbl><w:tr>\(cell("n", ""))\(cell("m", ""))</w:tr></w:tbl><w:p/></w:tc>"
        let result = try document("<w:tbl><w:tr>\(cell("large", "<w:tcPr><w:gridSpan w:val=\"2\"/></w:tcPr>"))</w:tr><w:tr>\(nested)\(cell("y", ""))</w:tr></w:tbl>")
        #expect(result.contents[0].tableBlock?.rows.map { $0.map(\.content.text) } == [["large", ""], ["x\u{2028}n m", "y"]])
    }

    @Test func foreignFilesAreRefused() {
        #expect(throws: ImportError.unreadable) { try WordReader.read(Data("bonjour".utf8)) }
        var zip = ZipWriter()
        zip.add("autre.txt", "x")
        let other = zip.finish()
        #expect(throws: ImportError.unreadable) { try WordReader.read(other) }
    }
}

struct ZipTests {
    @Test func filesRoundTrip() throws {
        var zip = ZipWriter()
        let long = String(repeating: "Répétition. ", count: 500)
        zip.add("long.txt", long)
        zip.add("dossier/é.bin", Data([1, 2, 3]))
        zip.add("vide", Data())
        let data = zip.finish()
        let archive = try ZipArchive(data)
        #expect(data.count < 700)
        #expect(try archive.contents(of: "long.txt") == Data(long.utf8))
        #expect(try archive.contents(of: "dossier/é.bin") == Data([1, 2, 3]))
        #expect(try archive.contents(of: "vide") == Data())
        #expect(try archive.contents(of: "absent") == nil)
        #expect(ZipWriter.checksum(Data("123456789".utf8)) == 0xCBF4_3926)
    }

    @Test func damagedArchivesAreRefused() {
        #expect(throws: ImportError.unreadable) { try ZipArchive(Data()) }
        #expect(throws: ImportError.unreadable) { try ZipArchive(Data(count: 64)) }
        #expect(throws: ImportError.unreadable) { try ZipArchive.inflate(Data([1]), size: ZipArchive.maximumSize + 1) }
        #expect(throws: ImportError.unreadable) { try ZipArchive.inflate(Data([1, 2, 3]), size: 40) }
    }
}
