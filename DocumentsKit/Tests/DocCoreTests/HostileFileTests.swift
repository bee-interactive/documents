import Foundation
import Testing
@testable import DocCore

struct HostileFileTests {
    static let numbering = """
    <w:numbering xmlns:w="w"><w:abstractNum w:abstractNumId="0"><w:lvl w:ilvl="0"><w:start w:val="\(Int.max)"/><w:numFmt w:val="decimal"/></w:lvl></w:abstractNum>\
    <w:num w:numId="1"><w:abstractNumId w:val="0"/></w:num></w:numbering>
    """
    static let checkbox = "<w:styles xmlns:w=\"w\"><w:style w:type=\"paragraph\" w:styleId=\"C\"><w:name w:val=\"Case à cocher\"/></w:style></w:styles>"
    static let links = "<Relationships><Relationship Id=\"r1\" Target=\"media/a.png\"/></Relationships>"

    func word(_ body: String, parts: [String: String] = [:]) throws -> ImportedDocument {
        var zip = ZipWriter()
        zip.add("word/document.xml", "<w:document \(WordWriter.declarations(Array(WordWriter.namespaces.keys)))><w:body>\(body)</w:body></w:document>")
        for (name, text) in parts {
            zip.add(name, text)
        }
        return try WordReader.read(zip.finish())
    }

    func nested(_ open: String, _ close: String = "", count: Int = 20_000) -> String {
        String(repeating: open, count: count) + "fond" + String(repeating: close, count: count)
    }

    func image(_ size: String) throws -> ImageBlock {
        let read = HTMLReader.read("<img \(size) src=\"data:image/png;base64,\(pixel.base64EncodedString())\">")
        return try #require(read.contents.first?.imageBlock)
    }

    @Test func listNumbersStopAtTheLargestOne() throws {
        let item = "<w:p><w:pPr><w:numPr><w:ilvl w:val=\"0\"/><w:numId w:val=\"1\"/></w:numPr></w:pPr><w:r><w:t>a</w:t></w:r></w:p>"
        let page = HTMLReader.read("<ol start=\(Int.max)><li>a</li><li>b</li></ol>")
        #expect(Numbering.numbers(for: page.contents) == [.max, .max])
        #expect(try Numbering.numbers(for: word(item + item, parts: ["word/numbering.xml": Self.numbering]).contents) == [.max, .max])
    }

    @Test func levelsAndSpansBelowZeroAreRaised() throws {
        #expect(HTMLReader.read("<p style='mso-list:l0 level\(Int.min) lfo1'>a</p>").contents.first?.textBlock?.level == 0)
        let table = try word("<w:tbl><w:tr><w:tc><w:tcPr><w:gridSpan w:val=\"\(Int.min)\"/></w:tcPr><w:p/></w:tc></w:tr></w:tbl>")
        #expect(table.contents.first?.tableBlock?.rows.map(\.count) == [1])
    }

    @Test(arguments: ["<div>", "<span>", "<blockquote>", "<ul><li>", "<table><tr><td>", "<table><tr><td>a<td>"])
    func deepPagesKeepTheirText(tag: String) {
        let read = HTMLReader.read(nested(tag))
        #expect(read.contents.contains { $0.displayText.contains("fond") })
    }

    @Test(arguments: [("<w:ins>", "</w:ins>"), ("<w:tbl><w:tr><w:tc>", "</w:tc></w:tr></w:tbl>"), ("<w:p><w:r><w:pict><w:txbxContent>", "</w:txbxContent></w:pict></w:r></w:p>")])
    func deepWordFilesAreRead(open: String, close: String) throws {
        let body = String(repeating: open, count: 5_000) + "<w:p/>" + String(repeating: close, count: 5_000)
        #expect(try word(body + "<w:p><w:r><w:t>après</w:t></w:r></w:p>").contents.last?.displayText == "après")
    }

    @Test func deepMarkdownKeepsItsText() {
        let read = MarkdownReader.read(nested("[", "](https://b.ch)", count: 1_000))
        #expect(read.contents.first?.displayText.contains("fond") == true)
    }

    @Test(arguments: ["nan", "inf", "-inf", "1e308"])
    func impossibleSizesAreIgnored(value: String) throws {
        let sized = try image("width=\(value) height=\(value)")
        let natural = try image("")
        #expect(sized.width == natural.width && sized.height == natural.height)
        let indented = try word("<w:p><w:pPr><w:ind w:left=\"\(value)\"/><w:spacing w:before=\"\(value)\"/></w:pPr><w:r><w:t>a</w:t></w:r></w:p>")
        #expect(indented.contents == [.text(TextBlock(.body, "a"))])
        let checked = try word("<w:p><w:pPr><w:pStyle w:val=\"C\"/><w:ind w:left=\"\(value)\"/></w:pPr><w:r><w:t>a</w:t></w:r></w:p>", parts: ["word/styles.xml": Self.checkbox])
        #expect(checked.contents == [.text(TextBlock(.checkbox, "a"))])
        let drawing = try word("<w:p><w:r><w:drawing><wp:extent cx=\"\(value)\" cy=\"\(value)\"/><a:blip r:embed=\"r1\"/></w:drawing></w:r></w:p>", parts: ["word/_rels/document.xml.rels": Self.links, "word/media/a.png": "x"])
        #expect(drawing.contents.first?.imageBlock?.width == 200)
    }

    @Test(.timeLimit(.minutes(1))) func declarationsAreSkippedQuickly() {
        #expect(HTMLReader.read(String(repeating: "<!a>", count: 50_000) + "fond").contents.map(\.displayText) == ["fond"])
    }
}
