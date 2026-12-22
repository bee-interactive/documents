import Foundation

public struct HTMLReader {
    static let skipped: Set<String> = ["head", "style", "script", "noscript", "template", "title", "meta", "link", "object", "iframe", "svg", "select", "button", "colgroup", "col"]
    static let containers: Set<String> = ["address", "article", "aside", "blockquote", "body", "caption", "center", "dd", "details", "div", "dl", "dt", "fieldset", "figcaption", "figure", "footer", "form", "header", "html", "main", "nav", "section", "summary", "p", "h1", "h2", "h3", "h4", "h5", "h6", "ul", "ol", "li", "pre", "table", "hr"]

    struct Context {
        var style = InlineStyle.plain
        var kind = TextKind.body
        var level = -1
        var alignment = ParagraphAlignment.left
        var isPreformatted = false
    }

    var result = ImportedDocument()
    var line = StyledText()
    var pending: TextBlock?
    var starts: [Int?] = []

    public static func read(_ html: String) -> ImportedDocument {
        guard let document = try? XMLDocument(xmlString: prepared(html), options: [.documentTidyHTML, .nodePreserveWhitespace, .nodeLoadExternalEntitiesNever]), let root = document.rootElement() else {
            return ImportedDocument()
        }
        var reader = HTMLReader()
        reader.walk(root.kid("body") ?? root, Context())
        reader.flush(Context())
        return reader.result
    }

    static func prepared(_ html: String) -> String {
        var html = html
        if let start = html.range(of: "<!--StartFragment-->"), let end = html.range(of: "<!--EndFragment-->"), start.upperBound < end.lowerBound {
            html = String(html[start.upperBound..<end.lowerBound])
        }
        for pattern in ["(?is)<!--.*?-->", "(?is)<!\\[.*?\\]>", "(?is)</?[ovwxm]:[^>]*>", "(?is)<(script|style)\\b.*?</\\1>"] {
            html = html.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        let checked = "(?i)<input\\b(?=[^>]*type=[\"']?checkbox)(?=[^>]*\\bchecked)[^>]*>"
        let unchecked = "(?i)<input\\b(?=[^>]*type=[\"']?checkbox)[^>]*>"
        html = html.replacingOccurrences(of: checked, with: "☑ ", options: .regularExpression)
        html = html.replacingOccurrences(of: unchecked, with: "☐ ", options: .regularExpression)
        guard html.range(of: "<html", options: .caseInsensitive) == nil else {
            return html
        }
        return "<html><head><meta charset=\"utf-8\"/></head><body>\(html)</body></html>"
    }

    static func css(_ element: XMLElement) -> [String: String] {
        guard let style = element.attr("style") else {
            return [:]
        }
        var table: [String: String] = [:]
        for rule in style.split(separator: ";") {
            let parts = rule.split(separator: ":", maxSplits: 1)
            if parts.count == 2 {
                table[parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            }
        }
        return table
    }

    static func styled(_ style: InlineStyle, by element: XMLElement, name: String, css: [String: String]) -> InlineStyle {
        var style = style
        switch name {
        case "b", "strong", "th": style.traits.insert(.bold)
        case "i", "em", "cite", "dfn", "var": style.traits.insert(.italic)
        case "u", "ins": style.traits.insert(.underline)
        case "s", "strike", "del": style.traits.insert(.strikethrough)
        case "mark": style.highlight = .yellow
        case "a": style.link = Markup.link(element.attr("href")) ?? style.link
        default: break
        }
        if let weight = css["font-weight"] {
            let isBold = weight.hasPrefix("bold") || (Int(weight) ?? 0) >= 600
            if isBold {
                style.traits.insert(.bold)
            } else if weight == "normal" || Int(weight) != nil {
                style.traits.remove(.bold)
            }
        }
        if let slant = css["font-style"] {
            if slant == "italic" || slant == "oblique" {
                style.traits.insert(.italic)
            } else if slant == "normal" {
                style.traits.remove(.italic)
            }
        }
        let decoration = css["text-decoration"] ?? css["text-decoration-line"] ?? ""
        if decoration.contains("underline"), style.link == nil {
            style.traits.insert(.underline)
        }
        if decoration.contains("line-through") {
            style.traits.insert(.strikethrough)
        }
        return style
    }

    static func alignment(_ element: XMLElement, css: [String: String], inherited: ParagraphAlignment) -> ParagraphAlignment {
        switch css["text-align"] ?? element.attr("align")?.lowercased() {
        case "center": .center
        case "right", "end": .right
        case "left", "start", "justify": .left
        default: inherited
        }
    }

    mutating func walk(_ node: XMLNode, _ context: Context) {
        for child in node.children ?? [] {
            if let element = child as? XMLElement {
                visit(element, context)
            } else if child.kind == .text {
                append(child.stringValue ?? "", context)
            }
        }
    }

    mutating func visit(_ element: XMLElement, _ context: Context) {
        let name = (element.localName ?? "").lowercased()
        guard !Self.skipped.contains(name) else {
            return
        }
        let css = Self.css(element)
        guard css["display"] != "none", css["mso-hide"] != "all" else {
            return
        }
        var context = context
        context.style = Self.styled(context.style, by: element, name: name, css: css)
        guard Self.containers.contains(name) else {
            switch name {
            case "br":
                if element.attr("class") == "Apple-interchange-newline" {
                    return
                }
                if css["page-break-before"] == "always" {
                    flush(context)
                    result.contents.append(.pageBreak)
                    return
                }
                line.append(StyledText(StyledText.lineBreak))
                pending = pending ?? block(context)
            case "img":
                image(element, context)
            default:
                walk(element, context)
            }
            return
        }
        flush(context)
        context.alignment = Self.alignment(element, css: css, inherited: context.alignment)
        if css["page-break-before"] == "always" || css["break-before"] == "page" {
            result.contents.append(.pageBreak)
        }
        switch name {
        case "h1", "h2", "h3", "h4", "h5", "h6":
            context.kind = name == "h1" ? .title : name == "h2" ? .subtitle : .heading
            context.style.traits.remove(.bold)
        case "blockquote":
            context.kind = .quote
        case "ul", "ol":
            context.kind = name == "ul" ? .bullet : .numbered
            context.level = min(context.level + 1, TextKind.maximumLevel)
            starts.append(element.attr("start").flatMap(Int.init))
            walk(element, context)
            starts.removeLast()
            return
        case "pre":
            context.isPreformatted = true
        case "hr":
            result.contents.append(.divider)
            return
        case "table":
            table(element, context)
            return
        case "p":
            wordParagraph(element, css: css, context: &context)
        default:
            break
        }
        let before = result.contents.count
        walk(element, context)
        if name == "p", line.isEmpty, result.contents.count == before {
            result.contents.append(.text(block(context)))
        }
        flush(context)
    }

    func wordParagraph(_ element: XMLElement, css: [String: String], context: inout Context) {
        let name = element.attr("class") ?? ""
        if name.hasPrefix("MsoTitle") {
            context.kind = .title
        } else if name.hasPrefix("MsoSubtitle") {
            context.kind = .subtitle
        } else if name.contains("Quote") {
            context.kind = .quote
        } else if let list = css["mso-list"], list != "ignore", list != "none" {
            let level = list.components(separatedBy: " ").first { $0.hasPrefix("level") }.flatMap { Int($0.dropFirst(5)) } ?? 1
            context.level = min(max(level - 1, 0), TextKind.maximumLevel)
            let marker = (element.stringValue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let isNumbered = marker.range(of: "^[0-9A-Za-z]{1,4}[.)]", options: .regularExpression) != nil
            context.kind = isNumbered ? .numbered : .bullet
        }
    }

    func block(_ context: Context) -> TextBlock {
        TextBlock(context.kind, "", alignment: context.alignment, level: context.kind.isList ? max(context.level, 0) : 0)
    }

    mutating func append(_ text: String, _ context: Context) {
        if context.isPreformatted {
            let text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: StyledText.lineBreak)
            line.append(StyledText(text, style: context.style))
            pending = pending ?? block(context)
            return
        }
        var collapsed = text.replacingOccurrences(of: "[ \\t\\r\\n]+", with: " ", options: .regularExpression)
        if collapsed.hasPrefix(" "), line.isEmpty || line.text.hasSuffix(" ") || line.text.hasSuffix(StyledText.lineBreak) {
            collapsed.removeFirst()
        }
        guard !collapsed.isEmpty else {
            return
        }
        pending = pending ?? block(context)
        line.append(StyledText(collapsed, style: context.style))
    }

    mutating func flush(_ context: Context) {
        defer {
            line = StyledText()
            pending = nil
        }
        guard var block = pending else {
            return
        }
        var content = line.trimmingTrailing(CharacterSet(charactersIn: " "))
        if content.text.hasSuffix(StyledText.lineBreak) {
            content = content.slice(0..<content.count - 1)
        }
        if content.text == Typography.space {
            content = StyledText()
        }
        if block.kind.isList {
            content = Self.withoutMarker(content, kind: block.kind)
            if let first = content.text.first, "☐☑☒".contains(first) {
                block.kind = .checkbox
                block.isChecked = first != "☐"
                content = WordReader.withoutMarker(content)
            }
            if block.kind == .numbered, let start = starts.last, let start {
                block.start = start == 1 ? nil : start
                starts[starts.count - 1] = nil
            }
        }
        block.content = content
        result.contents.append(.text(block))
    }

    static func withoutMarker(_ text: StyledText, kind: TextKind) -> StyledText {
        let pattern = kind == .numbered ? "^[0-9A-Za-z]{1,4}[.)][ \u{A0}]{2,}" : "^[·•o§▪◦\u{F0B7}\u{F0A7}–-][ \u{A0}]{2,}"
        guard let range = text.text.range(of: pattern, options: .regularExpression) else {
            return text
        }
        return text.slice(text.text[range].utf16.count..<text.count)
    }

    mutating func image(_ element: XMLElement, _ context: Context) {
        let name = element.attr("alt") ?? ""
        guard let source = element.attr("src"), let data = Markup.image(fromDataURL: source), let natural = ImageKind.size(of: data) else {
            if !name.isEmpty {
                append(name, context)
            }
            return
        }
        flush(context)
        let id = ImageID()
        let width = element.attr("width").flatMap(Double.init) ?? natural.width
        let height = element.attr("height").flatMap(Double.init) ?? width * natural.height / max(natural.width, 1)
        result.images[id] = data
        result.contents.append(.image(ImageBlock(image: id, width: max(width, 1) * 0.75, height: max(height, 1) * 0.75, alignment: context.alignment, name: name)))
    }

    static func rows(_ element: XMLElement) -> [XMLElement] {
        element.kids.flatMap { kid -> [XMLElement] in
            switch kid.localName?.lowercased() {
            case "tr": [kid]
            case "thead", "tbody", "tfoot": rows(kid)
            default: []
            }
        }
    }

    mutating func table(_ element: XMLElement, _ context: Context) {
        var rows: [[TableCell]] = []
        var blocked: [Int: Int] = [:]
        for row in Self.rows(element) {
            var cells: [TableCell] = []
            func skip() {
                while let remaining = blocked[cells.count], remaining > 0 {
                    blocked[cells.count] = remaining - 1
                    cells.append(TableCell())
                }
            }
            for cell in row.kids where ["td", "th"].contains(cell.localName?.lowercased()) {
                skip()
                let columns = min(max(cell.attr("colspan").flatMap(Int.init) ?? 1, 1), 60)
                let height = min(max(cell.attr("rowspan").flatMap(Int.init) ?? 1, 1), 1_000)
                for column in 0..<columns {
                    if height > 1 {
                        blocked[cells.count] = height - 1
                    }
                    cells.append(column == 0 ? self.cell(cell, isHeader: rows.isEmpty, context) : TableCell())
                }
            }
            skip()
            if !cells.isEmpty {
                rows.append(cells)
            }
        }
        guard let first = rows.first else {
            return
        }
        if rows.count == 1, first.count == 1 {
            walk(element, context)
            flush(context)
            return
        }
        result.contents.append(.table(TableBlock(rows: rows)))
    }

    mutating func cell(_ element: XMLElement, isHeader: Bool, _ context: Context) -> TableCell {
        var inner = HTMLReader()
        var style = Self.styled(context.style, by: element, name: isHeader ? "td" : element.localName?.lowercased() ?? "", css: Self.css(element))
        if isHeader {
            style.traits.remove(.bold)
        }
        let alignment = Self.alignment(element, css: Self.css(element), inherited: .left)
        let nested = Context(style: style, alignment: alignment)
        inner.walk(element, nested)
        inner.flush(nested)
        var lines: [StyledText] = []
        for content in inner.result.contents {
            if case let .text(block) = content {
                lines.append(block.kind.isList ? StyledText(PlainText.text(for: [content])) : block.content)
            } else if case let .table(table) = content {
                lines += table.rows.map { StyledText.joined($0.map(\.content), separator: " ") }
            }
        }
        var text = StyledText.joined(lines.filter { !$0.isEmpty }, separator: StyledText.lineBreak)
        if isHeader {
            text.restyle(0..<text.count) { $0.traits.remove(.bold) }
        }
        return TableCell(text, alignment: inner.result.contents.first?.textBlock?.alignment ?? alignment)
    }
}
