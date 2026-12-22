import Foundation

public struct WordReader {
    struct ParagraphStyle {
        var kind: TextKind?
        var traits: InlineTraits = []
        var list: (id: Int, level: Int)?
        var parent: String?
    }

    struct Level {
        var format: String
        var start: Int
    }

    let archive: ZipArchive
    var targets: [String: String] = [:]
    var styles: [String: ParagraphStyle] = [:]
    var lists: [Int: [Int: Level]] = [:]
    var counters: [Int: [Int: Int]] = [:]
    var result = ImportedDocument()
    var omissions: Set<String> = []
    var field: [String] = []
    var fieldIsResult = false

    public static func read(_ data: Data) throws -> ImportedDocument {
        var reader = try WordReader(archive: ZipArchive(data))
        return try reader.read()
    }

    init(archive: ZipArchive) {
        self.archive = archive
    }

    mutating func read() throws -> ImportedDocument {
        guard let root = part("word/document.xml"), let body = root.kid("body") else {
            throw ImportError.unreadable
        }
        readRelationships()
        readStyles()
        readNumbering()
        readPage(body)
        appendExtras(prefix: "header")
        blocks(in: body)
        appendExtras(prefix: "footer")
        appendNotes("footnotes", element: "footnote")
        appendNotes("endnotes", element: "endnote")
        result.contents = Numbering.simplified(result.contents)
        result.omissions = omissions.sorted()
        return result
    }

    func part(_ name: String) -> XMLElement? {
        guard let data = try? archive.contents(of: name) else {
            return nil
        }
        return try? XMLDocument(data: data, options: [.nodePreserveWhitespace, .nodeLoadExternalEntitiesNever]).rootElement()
    }

    mutating func readRelationships() {
        for relation in part("word/_rels/document.xml.rels")?.kids ?? [] {
            if let id = relation.attr("Id"), let target = relation.attr("Target") {
                targets[id] = target
            }
        }
    }

    mutating func readStyles() {
        guard let root = part("word/styles.xml") else {
            return
        }
        let defaults = root.kid("docDefaults")?.kid("rPrDefault")?.kid("rPr")?.kid("rFonts")
        result.font = (defaults?.attr("ascii")).flatMap(DocumentFont.named)
        for style in root.kids("style") where style.attr("type") == "paragraph" {
            guard let id = style.attr("styleId") else {
                continue
            }
            let name = (style.value("name") ?? id).lowercased()
            var entry = ParagraphStyle(kind: Self.kind(named: name), parent: style.value("basedOn"))
            if entry.kind == nil, let level = style.kid("pPr")?.value("outlineLvl").flatMap(Int.init), level < 9 {
                entry.kind = Self.heading(level + 1)
            }
            if entry.kind == nil || entry.kind == .body {
                entry.traits = Self.traits(style.kid("rPr"))
            }
            entry.list = Self.list(style.kid("pPr"))
            styles[id] = entry
        }
    }

    static func heading(_ level: Int) -> TextKind {
        switch level {
        case 1: .title
        case 2: .subtitle
        default: .heading
        }
    }

    static func kind(named name: String) -> TextKind? {
        for prefix in ["heading ", "titre "] where name.hasPrefix(prefix) {
            if let level = Int(name.dropFirst(prefix.count)) {
                return heading(level)
            }
        }
        switch name {
        case "title", "titre": return .title
        case "subtitle", "sous-titre": return .subtitle
        case "quote", "intense quote", "citation", "citation intense": return .quote
        case "case à cocher": return .checkbox
        case "normal": return .body
        default: return nil
        }
    }

    mutating func readNumbering() {
        guard let root = part("word/numbering.xml") else {
            return
        }
        var definitions: [String: [Int: Level]] = [:]
        for definition in root.kids("abstractNum") {
            var levels: [Int: Level] = [:]
            for level in definition.kids("lvl") {
                levels[Int(level.attr("ilvl") ?? "") ?? 0] = Level(format: level.value("numFmt") ?? "decimal", start: level.value("start").flatMap(Int.init) ?? 1)
            }
            definitions[definition.attr("abstractNumId") ?? ""] = levels
        }
        for list in root.kids("num") {
            guard let id = list.attr("numId").flatMap(Int.init) else {
                continue
            }
            var levels = definitions[list.value("abstractNumId") ?? ""] ?? [:]
            for change in list.kids("lvlOverride") {
                let index = change.attr("ilvl").flatMap(Int.init) ?? 0
                if let start = change.value("startOverride").flatMap(Int.init) {
                    levels[index] = Level(format: levels[index]?.format ?? "decimal", start: start)
                }
            }
            lists[id] = levels
        }
    }

    mutating func readPage(_ body: XMLElement) {
        guard let size = body.descendants("pgSz").last, let width = size.attr("w").flatMap(Double.init), let height = size.attr("h").flatMap(Double.init) else {
            return
        }
        result.format = PageFormat.nearest(width: width / 20, height: height / 20)
    }

    mutating func appendExtras(prefix: String) {
        for name in archive.entries.keys.sorted() where name.hasPrefix("word/\(prefix)") && name.hasSuffix(".xml") {
            guard let root = part(name) else {
                continue
            }
            let hasText = root.descendants("t").contains { !($0.stringValue ?? "").trimmingCharacters(in: .whitespaces).isEmpty }
            let isPageNumber = root.descendants("instrText").contains { ($0.stringValue ?? "").contains("PAGE") }
            if hasText, !isPageNumber {
                blocks(in: root)
            }
        }
    }

    mutating func appendNotes(_ part: String, element: String) {
        guard let root = self.part("word/\(part).xml") else {
            return
        }
        for note in root.kids(element) where note.attr("type") == nil || note.attr("type") == "normal" {
            blocks(in: note)
        }
    }

    mutating func blocks(in container: XMLElement) {
        for element in container.kids {
            switch element.localName {
            case "p":
                paragraph(element)
            case "tbl":
                result.contents.append(.table(table(element)))
            case "sdt":
                element.kid("sdtContent").map { blocks(in: $0) }
            case "ins", "moveTo", "customXml", "smartTag":
                blocks(in: element)
            case "AlternateContent":
                alternative(element).map { blocks(in: $0) }
            case "altChunk":
                omissions.insert("contenu incorporé")
            default:
                break
            }
        }
    }

    func alternative(_ element: XMLElement) -> XMLElement? {
        element.kid("Fallback") ?? element.kid("Choice")
    }

    static func traits(_ properties: XMLElement?) -> InlineTraits {
        var traits: InlineTraits = []
        guard let properties else {
            return traits
        }
        if properties.flag("b") == true {
            traits.insert(.bold)
        }
        if properties.flag("i") == true {
            traits.insert(.italic)
        }
        if properties.flag("u") == true {
            traits.insert(.underline)
        }
        if properties.flag("strike") == true || properties.flag("dstrike") == true {
            traits.insert(.strikethrough)
        }
        return traits
    }

    static func list(_ properties: XMLElement?) -> (id: Int, level: Int)? {
        guard let numbering = properties?.kid("numPr") else {
            return nil
        }
        return (numbering.value("numId").flatMap(Int.init) ?? -1, numbering.value("ilvl").flatMap(Int.init) ?? 0)
    }

    func resolved(_ id: String?) -> ParagraphStyle {
        var result = ParagraphStyle()
        var next = id
        var seen: Set<String> = []
        while let current = next, seen.insert(current).inserted, let style = styles[current] {
            result.kind = result.kind ?? style.kind
            result.list = result.list ?? style.list
            result.traits.formUnion(style.traits)
            next = style.parent
        }
        return result
    }

    struct Pieces {
        enum Piece {
            case text(StyledText)
            case image(ImageBlock)
            case pageBreak
            case box(XMLElement)
        }

        var pieces: [Piece] = []
        var isChecked: Bool?

        mutating func add(_ text: StyledText) {
            if case var .text(last) = pieces.last {
                last.append(text)
                pieces[pieces.count - 1] = .text(last)
            } else {
                pieces.append(.text(text))
            }
        }
    }

    mutating func paragraph(_ element: XMLElement) {
        let properties = element.kid("pPr")
        let style = resolved(properties?.value("pStyle"))
        var block = TextBlock(style.kind ?? .body)
        if block.kind == .body, let outline = properties?.value("outlineLvl").flatMap(Int.init), outline < 9 {
            block.kind = Self.heading(outline + 1)
        }
        switch properties?.value("jc") {
        case "center": block.alignment = .center
        case "right", "end": block.alignment = .right
        default: break
        }
        if properties?.flag("pageBreakBefore") == true {
            result.contents.append(.pageBreak)
        }
        if let list = Self.list(properties) ?? style.list, list.id > 0 {
            apply(list, to: &block)
        }
        if !block.kind.isList {
            let left = properties?.kid("ind").flatMap { $0.attr("left") ?? $0.attr("start") }.flatMap(Double.init) ?? 0
            if block.kind != .quote, left > 0 {
                block.indent = min(left / 20, 400)
            }
        } else if block.kind == .checkbox, let left = properties?.kid("ind")?.attr("left").flatMap(Double.init) {
            block.level = min(max(Int((left / 360).rounded()) - 1, 0), TextKind.maximumLevel)
        }
        if let before = properties?.kid("spacing")?.attr("before").flatMap(Double.init) {
            block.spaceBefore = min(max(before / 20 - block.kind.defaultSpaceBefore, 0), 400)
        }
        var pieces = Pieces()
        inline(element, style: InlineStyle(block.kind.isHeading ? [] : style.traits), into: &pieces)
        if let checked = pieces.isChecked, block.kind == .body || block.kind.isList {
            block.kind = .checkbox
            block.indent = 0
            block.isChecked = checked
        }
        if pieces.pieces.isEmpty, properties?.kid("pBdr")?.kid("bottom") != nil || properties?.kid("pBdr")?.kid("top") != nil {
            result.contents.append(.divider)
        } else {
            emit(pieces, as: block)
        }
        if properties?.kid("sectPr") != nil, properties?.kid("sectPr")?.value("type") != "continuous" {
            result.contents.append(.pageBreak)
        }
    }

    mutating func emit(_ pieces: Pieces, as block: TextBlock) {
        guard !pieces.pieces.isEmpty else {
            result.contents.append(.text(block))
            return
        }
        var isFirst = true
        for piece in pieces.pieces {
            switch piece {
            case let .text(text):
                var next = isFirst ? block : block.continuation("")
                next.content = isFirst && block.kind == .checkbox ? Self.withoutMarker(text) : text
                if !isFirst, next.content.text.trimmingCharacters(in: .whitespaces).isEmpty {
                    continue
                }
                result.contents.append(.text(next))
                isFirst = false
            case let .image(image):
                var image = image
                image.alignment = block.alignment
                result.contents.append(.image(image))
            case .pageBreak:
                result.contents.append(.pageBreak)
            case let .box(content):
                blocks(in: content)
            }
        }
    }

    static func withoutMarker(_ text: StyledText) -> StyledText {
        let trimmed = text.text.drop { "☐☒☑\t \u{A0}".contains($0) }
        return text.slice(text.count - trimmed.utf16.count..<text.count)
    }

    mutating func apply(_ list: (id: Int, level: Int), to block: inout TextBlock) {
        let level = lists[list.id]?[list.level] ?? Level(format: "decimal", start: 1)
        guard level.format != "none", !block.kind.isHeading else {
            return
        }
        block.level = min(max(list.level, 0), TextKind.maximumLevel)
        guard level.format != "bullet" else {
            block.kind = .bullet
            return
        }
        block.kind = .numbered
        let number = counters[list.id]?[list.level].map { $0 + 1 } ?? level.start
        counters[list.id, default: [:]][list.level] = number
        for deeper in counters[list.id, default: [:]].keys where deeper > list.level {
            counters[list.id]?[deeper] = nil
        }
        block.start = number
    }

    mutating func inline(_ container: XMLElement, style: InlineStyle, into pieces: inout Pieces) {
        for element in container.kids {
            switch element.localName {
            case "r":
                run(element, style: style, into: &pieces)
            case "hyperlink":
                var linked = style
                linked.link = Markup.link(element.attr("id").flatMap { targets[$0] })
                inline(element, style: linked, into: &pieces)
            case "sdt":
                if let checkbox = element.kid("sdtPr")?.kid("checkbox") {
                    pieces.isChecked = checkbox.flag("checked") ?? false
                }
                element.kid("sdtContent").map { inline($0, style: style, into: &pieces) }
            case "ins", "moveTo", "smartTag", "customXml", "fldSimple", "dir", "bdo":
                inline(element, style: style, into: &pieces)
            case "AlternateContent":
                alternative(element).map { inline($0, style: style, into: &pieces) }
            case "oMath", "oMathPara":
                pieces.add(StyledText(element.descendants("t").compactMap(\.stringValue).joined(), style: style))
            default:
                break
            }
        }
    }

    mutating func run(_ element: XMLElement, style: InlineStyle, into pieces: inout Pieces) {
        let properties = element.kid("rPr")
        guard properties?.flag("vanish") != true else {
            return
        }
        var style = style
        for (name, trait) in [("b", InlineTraits.bold), ("i", .italic), ("strike", .strikethrough)] {
            if let isOn = properties?.flag(name) {
                if isOn {
                    style.traits.insert(trait)
                } else {
                    style.traits.remove(trait)
                }
            }
        }
        if style.link == nil {
            if let isUnderlined = properties?.flag("u") {
                if isUnderlined {
                    style.traits.insert(.underline)
                } else {
                    style.traits.remove(.underline)
                }
            }
            style.color = Self.color(properties?.value("color")) ?? style.color
        }
        if let highlight = Self.highlight(properties) {
            style.highlight = highlight
        }
        contents(of: element, style: style, into: &pieces)
    }

    mutating func contents(of element: XMLElement, style: InlineStyle, into pieces: inout Pieces) {
        for child in element.kids {
            switch child.localName {
            case "t":
                if field.isEmpty || fieldIsResult {
                    pieces.add(StyledText(child.stringValue ?? "", style: style))
                }
            case "tab", "ptab":
                pieces.add(StyledText("\t", style: style))
            case "br", "cr":
                if child.attr("type") == "page" {
                    pieces.pieces.append(.pageBreak)
                } else {
                    pieces.add(StyledText(StyledText.lineBreak, style: style))
                }
            case "noBreakHyphen":
                pieces.add(StyledText("\u{2011}", style: style))
            case "sym":
                symbol(child, style: style, into: &pieces)
            case "drawing", "pict", "object":
                drawing(child, into: &pieces)
            case "AlternateContent":
                alternative(child).map { contents(of: $0, style: style, into: &pieces) }
            case "fldChar":
                switch child.attr("fldCharType") {
                case "begin":
                    field.append("")
                    fieldIsResult = false
                case "separate":
                    fieldIsResult = true
                default:
                    _ = field.popLast()
                    fieldIsResult = !field.isEmpty
                }
            default:
                break
            }
        }
    }

    mutating func symbol(_ element: XMLElement, style: InlineStyle, into pieces: inout Pieces) {
        guard let code = element.attr("char").flatMap({ UInt32($0, radix: 16) }), let scalar = Unicode.Scalar(code), !(0xE000...0xF8FF).contains(code) else {
            pieces.add(StyledText("•", style: style))
            omissions.insert("symboles")
            return
        }
        pieces.add(StyledText(String(Character(scalar)), style: style))
    }

    mutating func drawing(_ element: XMLElement, into pieces: inout Pieces) {
        for box in element.descendants("txbxContent").prefix(1) {
            pieces.pieces.append(.box(box))
            return
        }
        let reference = element.descendants("blip").first?.attr("embed") ?? element.descendants("imagedata").first?.attr("id")
        guard let reference, let target = targets[reference] else {
            omissions.insert("dessins")
            return
        }
        let path = target.hasPrefix("/") ? String(target.dropFirst()) : "word/" + target
        guard let data = try? archive.contents(of: path), !data.isEmpty else {
            omissions.insert("images")
            return
        }
        let id = ImageID()
        let natural = ImageKind.size(of: data)
        let extent = element.descendants("extent").first
        let emu = 12_700.0
        var width = natural?.width ?? 200
        var height = natural?.height ?? 150
        if let extent, let wide = extent.attr("cx").flatMap(Double.init), let high = extent.attr("cy").flatMap(Double.init) {
            width = wide / emu
            height = high / emu
        }
        let name = element.descendants("docPr").first?.attr("descr") ?? ""
        result.images[id] = data
        pieces.pieces.append(.image(ImageBlock(image: id, width: max(width, 1), height: max(height, 1), name: name)))
    }

    static func color(_ value: String?) -> TextColor? {
        guard let value, value.count == 6, let rgb = UInt32(value, radix: 16), rgb != 0 else {
            return nil
        }
        return TextColor(rgb: rgb)
    }

    static let highlights: [String: TextColor] = [
        "yellow": .yellow, "green": .green, "cyan": .blue, "blue": .blue, "magenta": .pink, "red": .pink,
        "darkYellow": .orange, "darkGreen": .green, "darkCyan": .blue, "darkBlue": .blue, "darkMagenta": .purple, "darkRed": .pink,
        "lightGray": .gray, "darkGray": .gray,
    ]

    static func highlight(_ properties: XMLElement?) -> TextColor? {
        if let name = properties?.value("highlight") {
            return highlights[name]
        }
        return color(properties?.kid("shd")?.attr("fill")).flatMap { $0.rgb == 0xFFFFFF ? nil : $0 }
    }

    mutating func table(_ element: XMLElement) -> TableBlock {
        var rows: [[TableCell]] = []
        for row in element.kids("tr") + element.kids("sdt").flatMap({ $0.descendants("tr") }) {
            var cells: [TableCell] = []
            for cell in row.kids("tc") + row.kids("sdt").flatMap({ $0.descendants("tc") }) {
                cells.append(self.cell(cell))
                let span = cell.kid("tcPr")?.value("gridSpan").flatMap(Int.init) ?? 1
                cells += Array(repeating: TableCell(), count: min(max(span - 1, 0), 60))
            }
            rows.append(cells)
        }
        let widths = element.kid("tblGrid")?.kids("gridCol").compactMap { $0.attr("w").flatMap(Double.init) }
        return TableBlock(rows: rows, widths: widths)
    }

    mutating func cell(_ element: XMLElement) -> TableCell {
        var inner = WordReader(archive: archive)
        inner.targets = targets
        inner.styles = styles
        inner.lists = lists
        inner.blocks(in: element)
        omissions.formUnion(inner.omissions)
        var lines: [StyledText] = []
        var alignment = ParagraphAlignment.left
        for (index, content) in inner.result.contents.enumerated() {
            switch content {
            case let .text(block):
                alignment = index == 0 ? block.alignment : alignment
                lines.append(block.kind.isList ? StyledText(PlainText.text(for: [content]).replacingOccurrences(of: "\n", with: StyledText.lineBreak)) : block.content)
            case let .table(table):
                lines += table.rows.map { StyledText.joined($0.map(\.content), separator: " ") }
            case .image:
                omissions.insert("images dans un tableau")
            case .divider, .pageBreak:
                break
            }
        }
        while lines.count > 1, lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return TableCell(.joined(lines, separator: StyledText.lineBreak), alignment: alignment)
    }
}
