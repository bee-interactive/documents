import Foundation
import Testing
@testable import DocCore

struct WordEdgeTests {
    func read(_ body: String, parts: [String: Data] = [:]) throws -> ImportedDocument {
        var zip = ZipWriter()
        zip.add("word/document.xml", Data("<w:document \(WordWriter.declarations(Array(WordWriter.namespaces.keys))) xmlns:v=\"urn:v\"><w:body>\(body)</w:body></w:document>".utf8))
        for (name, data) in parts {
            zip.add(name, data)
        }
        return try WordReader.read(zip.finish())
    }

    func relationships(_ targets: [String: String]) -> Data {
        let links = targets.map { "<Relationship Id=\"\($0.key)\" Type=\"image\" Target=\"\($0.value)\"/>" }.joined()
        return Data("<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(links)</Relationships>".utf8)
    }

    @Test func trackedInsertionsAndWrappersKeepTheirText() throws {
        let read = try read("""
        <w:ins><w:p><w:r><w:t>Inséré</w:t></w:r></w:p></w:ins>\
        <w:customXml><w:p><w:smartTag><w:r><w:t>Balisé</w:t></w:r></w:smartTag></w:p></w:customXml>\
        <w:p><m:oMath><m:r><m:t>a+b</m:t></m:r></m:oMath></w:p>
        """)
        #expect(read.contents.map(\.displayText) == ["Inséré", "Balisé", "a+b"])
    }

    @Test func runsCanSwitchAStyleOff() throws {
        let styles = Data("""
        <w:styles xmlns:w="\(WordWriter.namespaces["w"]!)"><w:style w:type="paragraph" w:styleId="Fort"><w:name w:val="Fort"/>\
        <w:rPr><w:i/><w:u w:val="single"/><w:dstrike/></w:rPr></w:style></w:styles>
        """.utf8)
        let read = try read("""
        <w:p><w:pPr><w:pStyle w:val="Fort"/></w:pPr><w:r><w:t xml:space="preserve">tout </w:t></w:r>\
        <w:r><w:rPr><w:i w:val="0"/><w:u w:val="none"/></w:rPr><w:t>rien</w:t></w:r></w:p>
        """, parts: ["word/styles.xml": styles])
        let content = try #require(read.contents.first?.textBlock?.content)
        #expect(content.style(at: 0).traits == [.italic, .underline, .strikethrough])
        #expect(content.style(at: 6).traits == [.strikethrough])
    }

    @Test func alternativesUseTheReadableVersion() throws {
        let read = try read("""
        <w:p><w:r><mc:AlternateContent xmlns:mc="http://schemas.openxmlformats.org/markup-compatibility/2006">\
        <mc:Choice Requires="x"><w:drawing/></mc:Choice><mc:Fallback><w:t>Repli</w:t></mc:Fallback></mc:AlternateContent></w:r></w:p>
        """)
        #expect(read.contents.map(\.displayText).contains("Repli"))
    }

    @Test func imagesAreFoundOrReported() throws {
        let picture = "<w:p><w:r><w:drawing><a:blip r:embed=\"ici\"/></w:drawing></w:r></w:p>"
        let found = try read(picture, parts: ["word/_rels/document.xml.rels": relationships(["ici": "/media/a.png"]), "media/a.png": pixel])
        #expect(found.contents.contains { $0.imageBlock?.width == 200 || $0.imageBlock != nil })
        #expect(found.images.count == 1)
        #expect(found.omissions.isEmpty)
        let lost = try read(picture, parts: ["word/_rels/document.xml.rels": relationships(["ici": "media/absente.png"])])
        #expect(lost.images.isEmpty)
        #expect(lost.omissions.contains("images"))
    }

    @Test func cellsFlattenWhatTheyCannotHold() throws {
        let nested = "<w:tbl><w:tr><w:tc><w:p><w:r><w:t>x</w:t></w:r></w:p></w:tc><w:tc><w:p><w:r><w:t>y</w:t></w:r></w:p></w:tc></w:tr></w:tbl>"
        let picture = "<w:p><w:r><w:drawing><a:blip r:embed=\"ici\"/></w:drawing></w:r></w:p>"
        let read = try read("""
        <w:tbl><w:sdt><w:sdtContent><w:tr><w:tc><w:p><w:r><w:t>Avant</w:t></w:r></w:p>\(nested)<w:p/></w:tc>\
        <w:sdt><w:sdtContent><w:tc>\(picture)</w:tc></w:sdtContent></w:sdt></w:tr></w:sdtContent></w:sdt></w:tbl>
        """, parts: ["word/_rels/document.xml.rels": relationships(["ici": "media/a.png"]), "word/media/a.png": pixel])
        let table = try #require(read.contents.compactMap(\.tableBlock).first)
        #expect(table.rows[0].map(\.content.text) == ["Avant\u{2028}x y", ""])
        #expect(read.omissions.contains("images dans un tableau"))
    }

    @Test func aRepeatedImageOrLinkIsStoredOnce() throws {
        let image = ImageID()
        let link = StyledText("ici", style: InlineStyle(link: "https://example.ch"))
        let contents: [BlockContent] = [text(link), text(link), .image(ImageBlock(image: image, width: 10, height: 10)), .image(ImageBlock(image: image, width: 20, height: 20))]
        let data = WordWriter.data(for: TextDocument(contents: contents), numbersPages: false) { _ in pixel }
        let archive = try ZipArchive(data)
        #expect(archive.entries.keys.filter { $0.hasPrefix("word/media/") }.count == 1)
        let relations = try String(decoding: archive.contents(of: "word/_rels/document.xml.rels") ?? Data(), as: UTF8.self)
        #expect(relations.components(separatedBy: "https://example.ch").count == 2)
        #expect(try WordReader.read(data).contents.compactMap(\.imageBlock).map(\.width) == [10, 20])
    }
}

struct HTMLEdgeTests {
    func read(_ html: String) -> [BlockContent] {
        HTMLReader.read(html).contents
    }

    @Test func inlineStylesFollowTheSheet() throws {
        let content = try #require(read("""
        <p><mark>a</mark><i>b<span style="font-style:normal">c</span></i><span style="font-style:oblique">d</span><span style="text-decoration:underline">e</span></p>
        """).first?.textBlock?.content)
        #expect(content.style(at: 0).highlight == .yellow)
        #expect((1..<5).map { content.style(at: $0).traits } == [.italic, [], .italic, .underline])
    }

    @Test func breaksAndEmptyParagraphsAreKept() {
        let contents = read("<p>a</p><p></p><p>b<br class=\"Apple-interchange-newline\"></p><p style=\"break-before:page\">c<br style=\"page-break-before:always\">d</p>")
        #expect(contents.map(\.displayText) == ["a", "", "b", BlockContent.objectCharacter, "c", BlockContent.objectCharacter, "d"])
    }

    @Test func imagesKeepTheirSizeAndName() throws {
        let source = "data:image/png;base64,\(pixel.base64EncodedString())"
        let image = try #require(read("<img src=\"\(source)\" width=\"40\" alt=\"Vue\">").first?.imageBlock)
        #expect(image.width == 30)
        #expect(image.height == 30)
        #expect(image.name == "Vue")
        #expect(read("<img src=\"\(source)\" width=\"40\" height=\"80\">").first?.imageBlock?.height == 60)
        #expect(read("<img src=\"https://example.ch/a.png\" alt=\"Vue\">").map(\.displayText) == ["Vue"])
        #expect(read("<img src=\"https://example.ch/a.png\">").isEmpty)
    }

    @Test func cellsFlattenWhatTheyCannotHold() throws {
        let table = try #require(read("""
        <table><caption>Titre</caption><tr><td><ul><li>un</li></ul><table><tr><td>x</td><td>y</td></tr></table></td><td><img src="data:image/png;base64,\(pixel.base64EncodedString())" alt="Vue"></td></tr></table>
        """).first?.tableBlock)
        #expect(table.rows[0].map(\.content.text) == ["• un\u{2028}x y", "Vue"])
    }

    @Test func wordListLevelsAreRead() {
        let contents = read("<p style=\"mso-list:l0 level3 lfo1\">1.&nbsp;&nbsp;Trois</p><p style=\"mso-list:l0\">·&nbsp;&nbsp;Un</p>")
        #expect(contents.compactMap(\.textBlock).map(\.level) == [2, 0])
        #expect(contents.map(\.displayText) == ["Trois", "Un"])
    }
}

struct MarkdownEdgeTests {
    func read(_ markdown: String) -> [BlockContent] {
        MarkdownReader.read(markdown).contents
    }

    @Test func escapesAndHardBreaks() {
        #expect(read("a\\\nb").map(\.displayText) == ["a\u{2028}b"])
        #expect(read("[a \\] b](https://example.ch)").map(\.displayText) == ["a ] b"])
        #expect(read("[jamais fermé").map(\.displayText) == ["[jamais fermé"])
        #expect(read("[a](jamais fermé").map(\.displayText) == ["[a](jamais fermé"])
        #expect(read("[`]`](https://example.ch)").map(\.displayText) == ["]"])
        #expect(read("[a ` b](https://example.ch)").map(\.displayText) == ["a ` b"])
        #expect(read("**a \\* `*` b**").map(\.displayText) == ["a * * b"])
    }

    @Test func referencesAreResolved() throws {
        let contents = read("[Un][site], [site][] et [site]. [Rien][absent]\n\n[site]: <https://example.ch> \"Titre\"")
        let content = try #require(contents.first?.textBlock?.content)
        #expect(content.text == "Un, site et site. [Rien][absent]")
        #expect(content.spans.compactMap(\.style.link) == Array(repeating: "https://example.ch", count: 3))
        #expect(contents.count == 1)
    }

    @Test func nestedMarkersAndShortRows() throws {
        #expect(read("-\ta\n\t- b").compactMap(\.textBlock).map(\.level) == [0, 1])
        #expect(read("- ").compactMap(\.textBlock).map(\.kind) == [.bullet])
        let table = try #require(read("| a | b |\n| :-: | --: |\n| 1 |").first?.tableBlock)
        #expect(table.columnCount == 2)
        #expect(table.rows[0].map(\.alignment) == [.center, .right])
        #expect(MarkdownWriter.markdown(for: [.table(table)]).contains("---:"))
    }

    @Test func aRepeatedImageIsDefinedOnce() {
        let image = ImageID()
        let contents: [BlockContent] = [.image(ImageBlock(image: image, width: 1, height: 1, name: "a")), .image(ImageBlock(image: image, width: 1, height: 1, name: "b"))]
        let markdown = MarkdownWriter.markdown(for: contents) { _ in pixel }
        #expect(markdown.components(separatedBy: "base64,").count == 2)
        #expect(MarkdownReader.read(markdown).contents.compactMap(\.imageBlock).count == 2)
    }
}

struct DamagedFileTests {
    func damaged(_ change: (inout Data) -> Void) -> Data {
        var zip = ZipWriter()
        zip.add("a", Data(repeating: 65, count: 400))
        zip.add("vide", Data())
        var data = zip.finish()
        change(&data)
        return data
    }

    func central(_ data: Data) -> Int {
        Int(ZipArchive.uint32(data, data.count - 6))
    }

    @Test func emptyEntriesAreRead() throws {
        #expect(try ZipArchive(damaged { _ in }).contents(of: "vide") == Data())
        #expect(try ZipArchive.inflate(Data(), size: 0).isEmpty)
    }

    @Test func eachDamageIsReported() throws {
        #expect(throws: ImportError.self) { try ZipArchive(damaged { $0[central($0)] = 0 }) }
        #expect(throws: ImportError.self) { try ZipArchive(damaged { $0[central($0) + 29] = 0xFF }) }
        let header = try ZipArchive(damaged { $0[0] = 0 })
        #expect(throws: ImportError.self) { try header.contents(of: "a") }
        let size = try ZipArchive(damaged { $0[central($0) + 22] = 0xFF })
        #expect(throws: ImportError.self) { try size.contents(of: "a") }
        let method = try ZipArchive(damaged { $0[central($0) + 10] = 99 })
        #expect(throws: ImportError.self) { try method.contents(of: "a") }
    }

    @Test func brokenMarkupIsRefusedAndLiteralTextKept() {
        #expect(XMLTree.read(Data("<a><b></a>".utf8)) == nil)
        #expect(XMLTree.read(Data("<a><![CDATA[1 < 2]]></a>".utf8))?.text == "1 < 2")
        #expect(HTMLReader.read("<p  class = 'x' >a</p  ><script>non").contents.map(\.displayText) == ["a"])
    }

    @Test func theFirstOfTheMonthIsWrittenInFull() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        #expect(Letter.date(calendar.date(from: DateComponents(year: 2027, month: 1, day: 1))!, calendar: calendar) == "le 1er janvier 2027")
    }
}
