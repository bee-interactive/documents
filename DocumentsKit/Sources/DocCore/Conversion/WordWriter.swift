import Foundation

public struct WordWriter {
    static let bulletList = 1
    static let namespaces = [
        "w": "http://schemas.openxmlformats.org/wordprocessingml/2006/main",
        "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships",
        "wp": "http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing",
        "a": "http://schemas.openxmlformats.org/drawingml/2006/main",
        "pic": "http://schemas.openxmlformats.org/drawingml/2006/picture",
        "mc": "http://schemas.openxmlformats.org/markup-compatibility/2006",
        "w14": "http://schemas.microsoft.com/office/word/2010/wordml",
    ]
    static let header = "<?xml version=\"1.0\" encoding=\"UTF-8\" standalone=\"yes\"?>\n"
    static let relationships = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"

    struct Media {
        let name: String
        let data: Data
    }

    let document: TextDocument
    let images: (ImageID) -> Data?
    let numbersPages: Bool
    var links: [(id: String, target: String)] = []
    var media: [ImageID: (id: String, media: Media)] = [:]
    var starts: [[Int]] = []
    var counters: [Int] = []
    var drawings = 0

    public static func data(for document: TextDocument, numbersPages: Bool = false, images: (ImageID) -> Data?) -> Data {
        withoutActuallyEscaping(images) { images in
            var writer = WordWriter(document: document, images: images, numbersPages: numbersPages)
            return writer.package()
        }
    }

    mutating func package() -> Data {
        let body = body()
        var zip = ZipWriter()
        zip.add("[Content_Types].xml", contentTypes)
        zip.add("_rels/.rels", Self.header + """
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\
        <Relationship Id="rId1" Type="\(Self.relationships)/officeDocument" Target="word/document.xml"/>\
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>\
        </Relationships>
        """)
        zip.add("docProps/core.xml", core)
        zip.add("word/document.xml", body)
        zip.add("word/styles.xml", styles)
        zip.add("word/numbering.xml", numbering)
        if numbersPages {
            zip.add("word/footer1.xml", Self.header + """
            <w:ftr \(Self.declarations(["w"]))><w:p><w:pPr><w:jc w:val="right"/></w:pPr>\
            <w:r><w:rPr><w:color w:val="707073"/><w:sz w:val="18"/></w:rPr><w:fldChar w:fldCharType="begin"/></w:r>\
            <w:r><w:rPr><w:color w:val="707073"/><w:sz w:val="18"/></w:rPr><w:instrText xml:space="preserve"> PAGE </w:instrText></w:r>\
            <w:r><w:rPr><w:color w:val="707073"/><w:sz w:val="18"/></w:rPr><w:fldChar w:fldCharType="end"/></w:r></w:p></w:ftr>
            """)
        }
        for entry in media.values.sorted(by: { $0.id < $1.id }) {
            zip.add("word/media/\(entry.media.name)", entry.media.data)
        }
        zip.add("word/_rels/document.xml.rels", documentRelationships)
        return zip.finish()
    }

    static func declarations(_ prefixes: [String]) -> String {
        prefixes.map { "xmlns:\($0)=\"\(namespaces[$0] ?? "")\"" }.joined(separator: " ")
    }

    static func twips(_ points: Double) -> Int {
        Int((points * 20).rounded())
    }

    mutating func body() -> String {
        let contents = document.contents
        let numbers = Numbering.numbers(for: contents)
        var xml = Self.header + "<w:document \(Self.declarations(["w", "r", "wp", "a", "pic", "mc", "w14"])) mc:Ignorable=\"w14\"><w:body>"
        for (index, content) in contents.enumerated() {
            switch content {
            case let .text(block):
                xml += paragraph(block, number: numbers[index])
            case let .table(table):
                xml += self.table(table)
                if index + 1 == contents.count || contents[index + 1].tableBlock != nil {
                    xml += "<w:p/>"
                }
            case let .image(image):
                xml += picture(image)
            case .divider:
                xml += "<w:p><w:pPr><w:pBdr><w:bottom w:val=\"single\" w:sz=\"6\" w:space=\"1\" w:color=\"C7C7CC\"/></w:pBdr></w:pPr></w:p>"
            case .pageBreak:
                xml += "<w:p><w:r><w:br w:type=\"page\"/></w:r></w:p>"
            }
        }
        let size = document.format.value.size
        let margin = Self.twips(PageFormat.margin)
        xml += "<w:sectPr>"
        if numbersPages {
            xml += "<w:footerReference w:type=\"default\" r:id=\"footer1\"/>"
        }
        xml += "<w:pgSz w:w=\"\(Self.twips(size.width))\" w:h=\"\(Self.twips(size.height))\"/>"
        xml += "<w:pgMar w:top=\"\(margin)\" w:right=\"\(margin)\" w:bottom=\"\(margin)\" w:left=\"\(margin)\" w:header=\"708\" w:footer=\"708\" w:gutter=\"0\"/></w:sectPr>"
        return xml + "</w:body></w:document>"
    }

    mutating func paragraph(_ block: TextBlock, number: Int?) -> String {
        var properties = ""
        if let style = Self.styleID(block.kind) {
            properties += "<w:pStyle w:val=\"\(style)\"/>"
        }
        switch block.kind {
        case .bullet:
            properties += "<w:numPr><w:ilvl w:val=\"\(block.level)\"/><w:numId w:val=\"\(Self.bulletList)\"/></w:numPr>"
        case .numbered:
            properties += "<w:numPr><w:ilvl w:val=\"\(block.level)\"/><w:numId w:val=\"\(list(for: number ?? 1, level: block.level))\"/></w:numPr>"
        default:
            break
        }
        if block.spaceBefore > 0 {
            properties += "<w:spacing w:before=\"\(Self.twips(block.kind.defaultSpaceBefore + block.spaceBefore))\"/>"
        }
        if block.kind == .checkbox {
            properties += "<w:ind w:left=\"\(360 * (block.level + 1))\" w:hanging=\"360\"/>"
        } else if block.indent > 0 {
            properties += "<w:ind w:left=\"\(Self.twips(block.indent))\"/>"
        }
        if block.alignment != .left {
            properties += "<w:jc w:val=\"\(block.alignment.rawValue)\"/>"
        }
        var xml = "<w:p>" + (properties.isEmpty ? "" : "<w:pPr>\(properties)</w:pPr>")
        if block.kind == .checkbox {
            xml += Self.checkbox(block.isChecked)
        }
        return xml + runs(block.content) + "</w:p>"
    }

    static func checkbox(_ isChecked: Bool) -> String {
        """
        <w:sdt><w:sdtPr><w14:checkbox><w14:checked w14:val="\(isChecked ? 1 : 0)"/>\
        <w14:checkedState w14:val="2612" w14:font="MS Gothic"/><w14:uncheckedState w14:val="2610" w14:font="MS Gothic"/></w14:checkbox></w:sdtPr>\
        <w:sdtContent><w:r><w:rPr><w:rFonts w:ascii="MS Gothic" w:eastAsia="MS Gothic" w:hAnsi="MS Gothic" w:hint="eastAsia"/></w:rPr>\
        <w:t>\(isChecked ? "☒" : "☐")</w:t></w:r></w:sdtContent></w:sdt><w:r><w:tab/></w:r>
        """
    }

    mutating func list(for number: Int, level: Int) -> Int {
        if !starts.isEmpty {
            let expected = counters[level] + 1
            if expected == number {
                counters[level] = number
                for deeper in counters.indices where deeper > level {
                    counters[deeper] = 0
                }
                return Self.bulletList + starts.count
            }
        }
        var start = Array(repeating: 1, count: TextKind.maximumLevel + 1)
        start[level] = number
        starts.append(start)
        counters = Array(repeating: 0, count: TextKind.maximumLevel + 1)
        counters[level] = number
        return Self.bulletList + starts.count
    }

    mutating func runs(_ content: StyledText) -> String {
        let content = content.withoutPlaceholders
        var xml = ""
        for run in content.runs {
            let text = content.text(in: run.range)
            let inner = "<w:r>" + Self.properties(run.style) + Self.characters(text) + "</w:r>"
            if let link = run.style.link {
                xml += "<w:hyperlink r:id=\"\(relationship(for: link))\">\(inner)</w:hyperlink>"
            } else {
                xml += inner
            }
        }
        return xml
    }

    static func properties(_ style: InlineStyle) -> String {
        var xml = ""
        if style.link != nil {
            xml += "<w:rStyle w:val=\"Lienhypertexte\"/>"
        }
        if style.traits.contains(.bold) {
            xml += "<w:b/>"
        }
        if style.traits.contains(.italic) {
            xml += "<w:i/>"
        }
        if style.traits.contains(.strikethrough) {
            xml += "<w:strike/>"
        }
        if let color = style.color {
            xml += "<w:color w:val=\"\(Markup.hex(color))\"/>"
        }
        if style.traits.contains(.underline) {
            xml += "<w:u w:val=\"single\"/>"
        }
        if let highlight = style.highlight {
            xml += "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"\(Markup.hex(highlight))\"/>"
        }
        return xml.isEmpty ? "" : "<w:rPr>\(xml)</w:rPr>"
    }

    static func characters(_ text: String) -> String {
        var xml = ""
        var pending = ""
        func flush() {
            if !pending.isEmpty {
                xml += "<w:t xml:space=\"preserve\">\(Markup.xml(pending))</w:t>"
                pending = ""
            }
        }
        for character in text {
            switch character {
            case "\u{2028}":
                flush()
                xml += "<w:br/>"
            case "\t":
                flush()
                xml += "<w:tab/>"
            default:
                pending.append(character)
            }
        }
        flush()
        return xml
    }

    mutating func relationship(for link: String) -> String {
        if let known = links.first(where: { $0.target == link }) {
            return known.id
        }
        let id = "link\(links.count + 1)"
        links.append((id, link))
        return id
    }

    mutating func table(_ table: TableBlock) -> String {
        let total = Self.twips(document.format.value.contentWidth)
        let widths = table.widths.map { Int((Double(total) * $0).rounded()) }
        let edges = ["top", "left", "bottom", "right", "insideH", "insideV"].map { "<w:\($0) w:val=\"single\" w:sz=\"4\" w:space=\"0\" w:color=\"C7C7CC\"/>" }.joined()
        var xml = "<w:tbl><w:tblPr><w:tblW w:w=\"\(total)\" w:type=\"dxa\"/><w:tblBorders>\(edges)</w:tblBorders><w:tblLayout w:type=\"fixed\"/>"
        xml += "<w:tblCellMar><w:top w:w=\"100\" w:type=\"dxa\"/><w:left w:w=\"120\" w:type=\"dxa\"/><w:bottom w:w=\"100\" w:type=\"dxa\"/><w:right w:w=\"120\" w:type=\"dxa\"/></w:tblCellMar></w:tblPr>"
        xml += "<w:tblGrid>" + widths.map { "<w:gridCol w:w=\"\($0)\"/>" }.joined() + "</w:tblGrid>"
        for (row, cells) in table.rows.enumerated() {
            xml += "<w:tr><w:trPr><w:cantSplit/>\(row == 0 ? "<w:tblHeader/>" : "")</w:trPr>"
            for (column, cell) in cells.enumerated() {
                xml += "<w:tc><w:tcPr><w:tcW w:w=\"\(widths[column])\" w:type=\"dxa\"/>\(row == 0 ? "<w:shd w:val=\"clear\" w:color=\"auto\" w:fill=\"F5F5F7\"/>" : "")</w:tcPr>"
                xml += "<w:p><w:pPr><w:pStyle w:val=\"\(row == 0 ? "EnTeteTableau" : "Tableau")\"/>"
                xml += cell.alignment == .left ? "" : "<w:jc w:val=\"\(cell.alignment.rawValue)\"/>"
                xml += "</w:pPr>" + runs(cell.content) + "</w:p></w:tc>"
            }
            xml += "</w:tr>"
        }
        return xml + "</w:tbl>"
    }

    mutating func picture(_ block: ImageBlock) -> String {
        guard let data = images(block.image), let kind = ImageKind(data) else {
            return "<w:p>" + runs(StyledText(block.name)) + "</w:p>"
        }
        let id: String
        if let known = media[block.image] {
            id = known.id
        } else {
            id = "image\(media.count + 1)"
            media[block.image] = (id, Media(name: "\(id).\(kind.rawValue)", data: data))
        }
        drawings += 1
        let width = Int((block.width * 12_700).rounded())
        let height = Int((block.height * 12_700).rounded())
        let name = Markup.xml(block.name)
        return """
        <w:p><w:pPr><w:spacing w:line="240" w:lineRule="auto"/>\(block.alignment == .left ? "" : "<w:jc w:val=\"\(block.alignment.rawValue)\"/>")</w:pPr>\
        <w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="\(width)" cy="\(height)"/>\
        <wp:docPr id="\(drawings)" name="Image \(drawings)" descr="\(name)"/>\
        <a:graphic><a:graphicData uri="\(Self.namespaces["pic"] ?? "")"><pic:pic><pic:nvPicPr><pic:cNvPr id="\(drawings)" name="\(id)"/><pic:cNvPicPr/></pic:nvPicPr>\
        <pic:blipFill><a:blip r:embed="\(id)"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>\
        <pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(width)" cy="\(height)"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic>\
        </wp:inline></w:drawing></w:r></w:p>
        """
    }

    static func styleID(_ kind: TextKind) -> String? {
        switch kind {
        case .title: "Titre1"
        case .subtitle: "Titre2"
        case .heading: "Titre3"
        case .body: nil
        case .quote: "Citation"
        case .bullet: "Listepuces"
        case .numbered: "Listenumros"
        case .checkbox: "Caseacocher"
        }
    }

    var contentTypes: String {
        let kinds = Set(media.values.compactMap { ImageKind($0.media.data) }).sorted { $0.rawValue < $1.rawValue }
        let base = "application/vnd.openxmlformats-officedocument.wordprocessingml"
        return Self.header + "<Types xmlns=\"http://schemas.openxmlformats.org/package/2006/content-types\">"
            + "<Default Extension=\"rels\" ContentType=\"application/vnd.openxmlformats-package.relationships+xml\"/><Default Extension=\"xml\" ContentType=\"application/xml\"/>"
            + kinds.map { "<Default Extension=\"\($0.rawValue)\" ContentType=\"\($0.mimeType)\"/>" }.joined()
            + "<Override PartName=\"/word/document.xml\" ContentType=\"\(base).document.main+xml\"/>"
            + "<Override PartName=\"/word/styles.xml\" ContentType=\"\(base).styles+xml\"/>"
            + "<Override PartName=\"/word/numbering.xml\" ContentType=\"\(base).numbering+xml\"/>"
            + (numbersPages ? "<Override PartName=\"/word/footer1.xml\" ContentType=\"\(base).footer+xml\"/>" : "")
            + "<Override PartName=\"/docProps/core.xml\" ContentType=\"application/vnd.openxmlformats-package.core-properties+xml\"/></Types>"
    }

    var documentRelationships: String {
        var xml = Self.header + "<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">"
        xml += "<Relationship Id=\"styles\" Type=\"\(Self.relationships)/styles\" Target=\"styles.xml\"/>"
        xml += "<Relationship Id=\"numbering\" Type=\"\(Self.relationships)/numbering\" Target=\"numbering.xml\"/>"
        if numbersPages {
            xml += "<Relationship Id=\"footer1\" Type=\"\(Self.relationships)/footer\" Target=\"footer1.xml\"/>"
        }
        for entry in media.values.sorted(by: { $0.id < $1.id }) {
            xml += "<Relationship Id=\"\(entry.id)\" Type=\"\(Self.relationships)/image\" Target=\"media/\(entry.media.name)\"/>"
        }
        for link in links {
            xml += "<Relationship Id=\"\(link.id)\" Type=\"\(Self.relationships)/hyperlink\" Target=\"\(Markup.xml(link.target))\" TargetMode=\"External\"/>"
        }
        return xml + "</Relationships>"
    }

    var core: String {
        let formatter = ISO8601DateFormatter()
        return Self.header + """
        <cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">\
        <dc:title>\(Markup.xml(document.displayTitle))</dc:title>\
        <dcterms:created xsi:type="dcterms:W3CDTF">\(formatter.string(from: document.created))</dcterms:created>\
        <dcterms:modified xsi:type="dcterms:W3CDTF">\(formatter.string(from: document.modified))</dcterms:modified></cp:coreProperties>
        """
    }

    var styles: String {
        let font = document.font.value.rawValue
        func style(_ id: String, _ name: String, _ paragraph: String = "", _ run: String = "", next: String? = nil) -> String {
            "<w:style w:type=\"paragraph\" w:styleId=\"\(id)\"><w:name w:val=\"\(name)\"/><w:basedOn w:val=\"Normal\"/>"
                + (next.map { "<w:next w:val=\"\($0)\"/>" } ?? "") + "<w:qFormat/><w:pPr>\(paragraph)</w:pPr><w:rPr>\(run)</w:rPr></w:style>"
        }
        func spacing(_ kind: TextKind) -> String {
            "<w:spacing w:before=\"\(Self.twips(kind.defaultSpaceBefore))\" w:line=\"\(Self.twips(kind.lineHeight))\" w:lineRule=\"atLeast\"/>"
        }
        func heading(_ id: String, _ level: Int, _ kind: TextKind) -> String {
            style(id, "heading \(level)", "<w:keepNext/><w:keepLines/>\(spacing(kind))<w:outlineLvl w:val=\"\(level - 1)\"/>", "<w:b/><w:sz w:val=\"\(Int(kind.fontSize * 2))\"/>", next: "Normal")
        }
        return Self.header + "<w:styles \(Self.declarations(["w"]))><w:docDefaults><w:rPrDefault><w:rPr>"
            + "<w:rFonts w:ascii=\"\(font)\" w:hAnsi=\"\(font)\" w:eastAsia=\"\(font)\" w:cs=\"\(font)\"/><w:sz w:val=\"22\"/><w:lang w:val=\"fr-CH\"/></w:rPr></w:rPrDefault>"
            + "<w:pPrDefault><w:pPr><w:spacing w:after=\"\(Self.twips(TextKind.spaceAfter))\" w:line=\"\(Self.twips(TextKind.body.lineHeight))\" w:lineRule=\"atLeast\"/></w:pPr></w:pPrDefault></w:docDefaults>"
            + "<w:style w:type=\"paragraph\" w:default=\"1\" w:styleId=\"Normal\"><w:name w:val=\"Normal\"/><w:qFormat/><w:rPr><w:rFonts w:ascii=\"\(font)\" w:hAnsi=\"\(font)\" w:eastAsia=\"\(font)\" w:cs=\"\(font)\"/><w:sz w:val=\"22\"/></w:rPr></w:style>"
            + heading("Titre1", 1, .title) + heading("Titre2", 2, .subtitle) + heading("Titre3", 3, .heading)
            + style("Citation", "Quote", "<w:pBdr><w:left w:val=\"single\" w:sz=\"18\" w:space=\"10\" w:color=\"D2D2D7\"/></w:pBdr><w:ind w:left=\"360\"/>")
            + style("Listepuces", "List Bullet") + style("Listenumros", "List Number") + style("Caseacocher", "Case à cocher")
            + style("Tableau", "Tableau", "<w:spacing w:after=\"0\"/>") + style("EnTeteTableau", "En-tête de tableau", "<w:spacing w:after=\"0\"/>", "<w:b/>")
            + "<w:style w:type=\"character\" w:styleId=\"Lienhypertexte\"><w:name w:val=\"Hyperlink\"/><w:rPr><w:color w:val=\"\(Markup.hex(TextColor(rgb: Accent.light)))\"/><w:u w:val=\"single\"/></w:rPr></w:style></w:styles>"
    }

    static let bullets = ["•", "◦", "▪", "–"]

    var numbering: String {
        func level(_ index: Int, _ format: String, _ text: String) -> String {
            "<w:lvl w:ilvl=\"\(index)\"><w:start w:val=\"1\"/><w:numFmt w:val=\"\(format)\"/><w:lvlText w:val=\"\(text)\"/><w:lvlJc w:val=\"left\"/>"
                + "<w:pPr><w:ind w:left=\"\(360 * (index + 1))\" w:hanging=\"360\"/></w:pPr></w:lvl>"
        }
        let formats = ["decimal", "lowerLetter", "lowerRoman", "decimal"]
        var xml = Self.header + "<w:numbering \(Self.declarations(["w"]))>"
        xml += "<w:abstractNum w:abstractNumId=\"0\"><w:multiLevelType w:val=\"hybridMultilevel\"/>" + Self.bullets.enumerated().map { level($0.offset, "bullet", $0.element) }.joined() + "</w:abstractNum>"
        xml += "<w:abstractNum w:abstractNumId=\"1\"><w:multiLevelType w:val=\"hybridMultilevel\"/>" + formats.enumerated().map { level($0.offset, $0.element, "%\($0.offset + 1).") }.joined() + "</w:abstractNum>"
        xml += "<w:num w:numId=\"\(Self.bulletList)\"><w:abstractNumId w:val=\"0\"/></w:num>"
        for (index, start) in starts.enumerated() {
            xml += "<w:num w:numId=\"\(Self.bulletList + index + 1)\"><w:abstractNumId w:val=\"1\"/>"
            xml += start.enumerated().map { "<w:lvlOverride w:ilvl=\"\($0.offset)\"><w:startOverride w:val=\"\($0.element)\"/></w:lvlOverride>" }.joined()
            xml += "</w:num>"
        }
        return xml + "</w:numbering>"
    }
}
