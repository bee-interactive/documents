import Foundation
import Testing
@testable import DocCore

struct HTMLTests {
    func read(_ html: String) -> [BlockContent] {
        HTMLReader.read(html).contents
    }

    @Test func structureAndEmphasisAreKept() {
        let contents = read("""
        <h1 style="font-size:40px;color:red">Titre</h1><h2>Sous-titre</h2><h4>Section</h4>
        <p style="font-family:Arial;background:yellow">Du <b>gras</b>, de l’<em>italique</em> et un <a href="https://example.ch">lien</a>.</p>
        <blockquote><p>Citation</p></blockquote><hr>
        <ul><li>un<ul><li>deux</li></ul></li></ul><ol start="4"><li>quatre</li><li>cinq</li></ol>
        <p align="right">a<br>b<br></p><pre>x
          y</pre>
        """)
        #expect(contents.map { $0.textBlock?.kind } == [.title, .subtitle, .heading, .body, .quote, nil, .bullet, .bullet, .numbered, .numbered, .body, .body])
        #expect(contents[0] == text("Titre", .title))
        #expect(contents[3].textBlock?.content.runs.map(\.style) == [.plain, bold, .plain, InlineStyle(.italic), .plain, InlineStyle(link: "https://example.ch"), .plain])
        #expect(contents[7].textBlock?.level == 1)
        #expect(contents[8].textBlock?.start == 4)
        #expect(contents[9].textBlock?.start == nil)
        #expect(contents[10] == .text(TextBlock(.body, "a\u{2028}b", alignment: .right)))
        #expect(contents[11] == text("x\u{2028}  y"))
    }

    @Test func wordListsAndTitles() {
        let contents = read("""
        <html><head><style>p{}</style></head><body><!--StartFragment-->
        <p class=MsoTitle>Rapport</p><p class=MsoSubtitle>Suite</p><p class=MsoIntenseQuote>Cité</p>
        <p class=MsoListParagraph style='mso-list:l0 level2 lfo1'><![if !supportLists]><span style='mso-list:Ignore'>·<span>&nbsp;&nbsp;&nbsp; </span></span><![endif]>puce<o:p></o:p></p>
        <p class=MsoListParagraph style='mso-list:l1 level1 lfo2'><span>1.<span>&nbsp;&nbsp;&nbsp; </span></span>numéro</p>
        <p class=MsoNormal><o:p>&nbsp;</o:p></p>
        <!--EndFragment--></body></html>
        """)
        #expect(contents == [text("Rapport", .title), text("Suite", .subtitle), text("Cité", .quote), .text(TextBlock(.bullet, "puce", level: 1)), text("numéro", .numbered), text("")])
    }

    @Test func googleDocsWrappersAreNotBold() {
        let contents = read("<b style=\"font-weight:normal\" id=\"docs-internal-guid-1\"><p><span style=\"font-weight:700\">Fort</span><span style=\"font-weight:400;font-style:italic;text-decoration:line-through\">doux</span></p></b>")
        #expect(contents[0].textBlock?.content.runs.map(\.style) == [bold, InlineStyle([.italic, .strikethrough])])
    }

    @Test func tablesBecomeTables() throws {
        let contents = read("""
        <table><thead><tr><th>Date</th><th style="text-align:right">Prix</th></tr></thead>
        <tbody><tr><td rowspan="2">mai</td><td>1</td></tr><tr><td>2<br>3</td></tr><tr><td colspan="2"><b>x</b></td></tr><tr></tr></tbody></table>
        <table><tr><td><p>seule</p></td></tr></table><table></table>
        """)
        let table = try #require(contents[0].tableBlock)
        #expect(table.rows.map { $0.map(\.content.text) } == [["Date", "Prix"], ["mai", "1"], ["", "2\u{2028}3"], ["x", ""]])
        #expect(table.rows[0][1].alignment == .right)
        #expect(table.rows[0][0].content.spans.isEmpty)
        #expect(table.rows[3][0].content.style(at: 0) == bold)
        #expect(contents.dropFirst() == [text("seule")])
    }

    @Test func hiddenPartsAndUnsafeLinksAreDropped() {
        #expect(read("<p>a<span style=\"display:none\">b</span><script>c()</script><a href=\"javascript:x()\">d</a></p>") == [text("ad")])
        #expect(read("<p>texte <img alt=\"schéma\" src=\"https://example.ch/a.png\"></p>") == [text("texte schéma")])
        #expect(read("bonjour\n  le   monde") == [text("bonjour le monde")])
        #expect(read("").isEmpty)
    }

    @Test func spacesBetweenStylesAreKept() {
        #expect(read("<p><b>a</b> <i>b</i>\n<u>c</u></p>").first?.textBlock?.content.text == "a b c")
    }

    @Test func untidyMarkupIsUnderstood() {
        #expect(read("<P>un<P CLASS=x>deux<ul><li>a<li>b</ul>3 < 4 <") == [text("un"), text("deux"), text("a", .bullet), text("b", .bullet), text("3 < 4")])
        #expect(read("<table><tr><td>a<td>b<tr><td><p>c</b></p></td></table>fin").first?.tableBlock?.rows.map { $0.map(\.content.text) } == [["a", "b"], ["c", ""]])
        #expect(read("a<!-- jamais fermé") == [text("a")])
        #expect(read("<p title=\"x > y\" hidden>a</p") == [text("a")])
        #expect(read("<p>a<br") == [text("a")])
        #expect(read("<a href=") == [])
    }

    @Test func checklistsFromOtherEditors() {
        #expect(read("<ul><li><input type=\"checkbox\" checked> fait</li><li><input type=checkbox>reste</li><li role=\"checkbox\" aria-checked=\"true\"><p>docs</p></li></ul><input type=text>") == [
            .text(TextBlock(.checkbox, "fait", isChecked: true)), text("reste", .checkbox), .text(TextBlock(.checkbox, "docs", isChecked: true)),
        ])
    }

    @Test func ourOwnMarkupRoundTrips() {
        let picture = ImageID()
        let contents: [BlockContent] = [
            text("Titre", .title), text("Sous", .subtitle), text("Section", .heading), text("Cité", .quote),
            text(StyledText("a & <b>", style: InlineStyle([.bold, .italic, .underline, .strikethrough], link: "https://example.ch"))),
            text("un", .bullet), .text(TextBlock(.bullet, "deux", level: 1)), text("trois", .numbered), .text(TextBlock(.checkbox, "fait", isChecked: true)), text("reste", .checkbox),
            .table(TableBlock(rows: [[TableCell("a"), TableCell("b", alignment: .right)], [TableCell("c"), TableCell("d")]])),
            .divider, .pageBreak, .text(TextBlock(.body, "x\u{2028}y", alignment: .center)),
            .image(ImageBlock(image: picture, width: 30, height: 15, name: "Photo")),
        ]
        let html = HTMLWriter.html(for: contents) { _ in pixel }
        var result = HTMLReader.read(html)
        #expect(result.images.values.map(\.self) == [pixel])
        if case var .image(image) = result.contents.last {
            image.image = picture
            result.contents[result.contents.count - 1] = .image(image)
        }
        #expect(result.contents == contents)
        #expect(HTMLWriter.html(for: [contents.last!]) == "<meta charset=\"utf-8\">")
        #expect(HTMLWriter.html(for: [text(StyledText("a", style: InlineStyle(color: .blue, highlight: .yellow)))]).contains("color:#E1EDFD;background-color:#FDF4CB"))
    }
}

struct MarkdownTests {
    func read(_ markdown: String) -> [BlockContent] {
        MarkdownReader.read(markdown).contents
    }

    @Test func blocksAreRecognized() {
        let contents = read("""
        # Titre #
        ## Sous
        ### Section
        ###### Petite

        Un paragraphe
        sur deux lignes  
        avec un saut

        Souligné
        ===
        Deux
        ---

        > Citation
        > suite
        >
        > autre

        ***
        ```swift
        let a = 1
        # pas un titre
        ```
        <!-- note
        cachée -->
        <div style="page-break-after: always"></div>
        """)
        #expect(contents == [
            text("Titre", .title), text("Sous", .subtitle), text("Section", .heading), text("Petite", .heading),
            text("Un paragraphe sur deux lignes\u{2028}avec un saut"), text("Souligné", .title), text("Deux", .subtitle),
            text("Citation suite", .quote), text("autre", .quote), .divider, text("let a = 1\u{2028}# pas un titre"), .pageBreak,
        ])
    }

    @Test func listsNestAndKeepTheirNumbers() {
        let contents = read("""
        - a
          - b
            suite
          - c
        * d
        - [x] fait
        - [ ] reste

        3. trois
        4. quatre
            - sous

        <!-- -->
        1) un
        """)
        #expect(contents == [
            text("a", .bullet), .text(TextBlock(.bullet, "b suite", level: 1)), .text(TextBlock(.bullet, "c", level: 1)), text("d", .bullet),
            .text(TextBlock(.checkbox, "fait", isChecked: true)), text("reste", .checkbox),
            .text(TextBlock(.numbered, "trois", start: 3)), text("quatre", .numbered), .text(TextBlock(.bullet, "sous", level: 1)),
            .text(TextBlock(.numbered, "un", start: 1)),
        ])
    }

    @Test(arguments: [
        ("**gras** et *italique*", ["gras", " et ", "italique"], [InlineTraits.bold, [], .italic]),
        ("***les deux***", ["les deux"], [[.bold, .italic]]),
        ("~~barré~~ __fort__ _doux_", ["barré", " ", "fort", " ", "doux"], [.strikethrough, [], .bold, [], .italic]),
        ("nom_de_fichier 2 * 3 * 4", ["nom_de_fichier 2 * 3 * 4"], [[]]),
        ("<u>sous</u> `a*b*` \\*brut\\* &amp; &eacute;", ["sous", " a*b* *brut* & é"], [.underline, []]),
        ("**non fermé", ["**non fermé"], [[]]),
    ] as [(String, [String], [InlineTraits])])
    func emphasis(markdown: String, pieces: [String], traits: [InlineTraits]) throws {
        let content = try #require(read(markdown).first?.textBlock?.content)
        #expect(content.runs.map { content.text(in: $0.range) } == pieces)
        #expect(content.runs.map(\.style.traits) == traits)
    }

    @Test func linksAndImages() throws {
        let content = try #require(read("[ici](https://example.ch/a_b \"titre\"), <https://bee.ch>, <a@b.ch>, [ref][R] et [local](../x)\n\n[r]: https://ref.ch").first?.textBlock?.content)
        #expect(content.text == "ici, https://bee.ch, a@b.ch, ref et local (../x)")
        #expect(content.spans.map(\.style.link) == ["https://example.ch/a_b", "https://bee.ch", "mailto:a@b.ch", "https://ref.ch"])
        #expect(read("![plan](plan.png) [seul] a<br>b") == [text("![plan](plan.png) [seul] a\u{2028}b")])
        let result = MarkdownReader.read("avant ![p][i] après\n\n![p][i]\n\n[i]: data:image/png;base64,\(pixel.base64EncodedString())")
        #expect(result.contents.map { $0.imageBlock != nil } == [false, true, false, true])
        #expect(result.images.count == 1)
    }

    @Test func tables() throws {
        let table = try #require(read("| A | B \\| C |\n|:---:|---:|\n| **x** | y<br>z |\n| seul |\n\nfin").first?.tableBlock)
        #expect(table.rows.map { $0.map(\.content.text) } == [["A", "B | C"], ["x", "y\u{2028}z"], ["seul", ""]])
        #expect(table.rows[0].map(\.alignment) == [.center, .right])
        #expect(table.rows[1][0].content.style(at: 0) == bold)
    }

    @Test func ourOwnMarkdownRoundTrips() {
        let picture = ImageID()
        let contents: [BlockContent] = [
            text("Titre *", .title), text("Sous", .subtitle), text("Section", .heading),
            text("# pas un titre"), text("- pas une liste"), text("12. non plus"), text("snake_case, 2 * 3, [x], <b>, ~~"),
            text(StyledText("gras lien fin", spans: [StyleSpan(start: 0, length: 4, style: bold), StyleSpan(start: 5, length: 4, style: InlineStyle([.italic, .underline], link: "https://example.ch/a(1)"))])),
            text("a\u{2028}b"), text("Cité\u{2028}suite", .quote),
            text("un", .bullet), .text(TextBlock(.bullet, "deux\u{2028}suite", level: 1)), .text(TextBlock(.bullet, "trois", level: 2)), .text(TextBlock(.checkbox, "fait", isChecked: true)),
            .text(TextBlock(.numbered, "sept", start: 7)), text("huit", .numbered), .text(TextBlock(.numbered, "neuf", level: 1)),
            .divider, .pageBreak,
            .table(TableBlock(rows: [[TableCell("a|b"), TableCell("c", alignment: .center)], [TableCell("d\u{2028}e"), TableCell("", alignment: .center)]])),
            text("fin"),
        ]
        let markdown = MarkdownWriter.markdown(for: contents + [.image(ImageBlock(image: picture, width: 0.75, height: 0.75, name: "Photo"))]) { _ in pixel }
        let result = MarkdownReader.read(markdown)
        for (left, right) in zip(result.contents, contents) {
            #expect(left == right)
        }
        #expect(result.contents.count == contents.count + 1)
        #expect(result.contents.last?.imageBlock?.name == "Photo")
        #expect(result.images.values.map(\.self) == [pixel])
    }

    @Test func listsThatRestartStaySeparate() {
        let contents: [BlockContent] = [text("a", .numbered), .text(TextBlock(.numbered, "b", start: 1))]
        let markdown = MarkdownWriter.markdown(for: contents + [text(.placeholder("Nom")), .image(ImageBlock(image: ImageID(), width: 1, height: 1, name: "Plan"))])
        #expect(markdown == "1. a\n\n<!-- -->\n\n1. b\n\nPlan\n")
        #expect(read(markdown) == [text("a", .numbered), .text(TextBlock(.numbered, "b", start: 1)), text("Plan")])
    }
}

struct PlainTextTests {
    @Test func linesBecomeParagraphs() {
        #expect(PlainText.blocks(from: "a\r\nb\rc\n") == [text("a"), text("b"), text("c")])
        #expect(PlainText.blocks(from: "a\u{0C}b\u{0C}") == [text("a"), .pageBreak, text("b"), .pageBreak])
        #expect(PlainText.blocks(from: "") == [text("")])
    }

    @Test func oldEncodingsAreRead() {
        #expect(PlainText.decode(Data("été".utf8)) == "été")
        #expect(PlainText.decode("été à Genève, déjà".data(using: .windowsCP1252)!) == "été à Genève, déjà")
        #expect(PlainText.decode(Data()) == "")
    }

    @Test func markersArePartOfTheText() {
        let contents: [BlockContent] = [
            text("Titre", .title), text("a", .bullet), .text(TextBlock(.numbered, "b\u{2028}c", level: 1)), .text(TextBlock(.checkbox, "d", isChecked: true)), text("e", .checkbox),
            .table(TableBlock(rows: [[TableCell("1"), TableCell("2")]])), .divider, .pageBreak,
        ]
        #expect(PlainText.text(for: contents) == "Titre\n• a\n\ta. b\nc\n☑ d\n☐ e\n1\t2\n---")
    }

    @Test func imagesAreIdentifiedByTheirContent() throws {
        #expect(ImageKind(pixel) == .png)
        #expect(ImageKind(Data("GIF89a".utf8)) == .gif)
        #expect(ImageKind(Data([0xFF, 0xD8, 0xFF, 0xE0])) == .jpeg)
        #expect(ImageKind(Data([1])) == nil)
        #expect(ImageKind.png.mimeType == "image/png")
        #expect(try #require(ImageKind.size(of: pixel)) == (1, 1))
        #expect(try #require(ImageKind.size(of: Data("GIF89a".utf8) + Data([4, 1, 3, 0]))) == (260, 3))
        let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0, 4, 0, 0, 0xFF, 0xC0, 0, 11, 8, 0, 20, 0, 40, 1, 0, 0, 0])
        #expect(try #require(ImageKind.size(of: jpeg)) == (40, 20))
        #expect(ImageKind.size(of: Data([0xFF, 0xD8, 0xFF, 0xD9])) == nil)
        #expect(ImageKind.size(of: Data([1, 2])) == nil)
    }

    @Test func blankImportsAreDetected() {
        #expect(ImportedDocument().isBlank)
        #expect(ImportedDocument(contents: [text(" ")]).isBlank)
        #expect(!ImportedDocument(contents: [.divider]).isBlank)
    }

    @Test func markupHelpers() {
        #expect(Markup.xml("a\u{0B}<b>\n") == "a&lt;b&gt;\n")
        #expect(Markup.decode("&#233;&#x20AC;&inconnu; & &nbsp;") == "é€&inconnu; & \u{A0}")
        #expect(Markup.link(" mailto:a@b.ch ") == "mailto:a@b.ch")
        #expect(Markup.link("file:///etc") == nil)
        #expect(Markup.image(fromDataURL: "data:text/plain,a") == nil)
    }
}
