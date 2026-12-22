import Foundation

public enum HTMLWriter {
    public static func html(for blocks: [BlockContent], images: (ImageID) -> Data? = { _ in nil }) -> String {
        var html = "<meta charset=\"utf-8\">"
        var open: [String] = []
        for content in blocks {
            guard let block = content.textBlock, block.kind.isList else {
                html += close(&open, to: 0)
                html += element(content, images: images)
                continue
            }
            let tag = block.kind == .numbered ? "ol" : "ul"
            html += close(&open, to: block.level + 1)
            if open.count == block.level + 1, open.last != tag {
                html += close(&open, to: block.level)
            }
            while open.count < block.level + 1 {
                html += block.kind == .numbered && open.count == block.level ? "<ol\(block.start.map { " start=\"\($0)\"" } ?? "")>" : "<\(tag)>"
                open.append(tag)
            }
            let marker = block.kind == .checkbox ? (block.isChecked ? "☑ " : "☐ ") : ""
            html += "<li>\(marker)\(inline(block.content))</li>"
        }
        return html + close(&open, to: 0)
    }

    static func close(_ open: inout [String], to depth: Int) -> String {
        var html = ""
        while open.count > depth, let tag = open.popLast() {
            html += "</\(tag)>"
        }
        return html
    }

    static func element(_ content: BlockContent, images: (ImageID) -> Data?) -> String {
        switch content {
        case let .text(block):
            let tag = switch block.kind {
            case .title: "h1"
            case .subtitle: "h2"
            case .heading: "h3"
            case .quote: "blockquote"
            default: "p"
            }
            let style = block.alignment == .left ? "" : " style=\"text-align:\(block.alignment.rawValue)\""
            return "<\(tag)\(style)>\(inline(block.content))</\(tag)>"
        case let .table(table):
            let rows = table.rows.enumerated().map { index, cells in
                let tag = index == 0 ? "th" : "td"
                return "<tr>" + cells.map { "<\(tag) style=\"text-align:\($0.alignment.rawValue)\">\(inline($0.content))</\(tag)>" }.joined() + "</tr>"
            }
            return "<table>\(rows.joined())</table>"
        case let .image(image):
            guard let data = images(image.image), let kind = ImageKind(data) else {
                return ""
            }
            let size = "width=\"\(Int(image.width / 0.75))\" height=\"\(Int(image.height / 0.75))\""
            return "<img alt=\"\(Markup.escape(image.name))\" \(size) src=\"data:\(kind.mimeType);base64,\(data.base64EncodedString())\">"
        case .divider:
            return "<hr>"
        case .pageBreak:
            return "<br style=\"page-break-before:always\">"
        }
    }

    static func inline(_ content: StyledText) -> String {
        content.runs.map { run in
            var html = Markup.escape(content.text(in: run.range)).replacingOccurrences(of: StyledText.lineBreak, with: "<br>")
            var css: [String] = []
            if let color = run.style.color {
                css.append("color:#\(Markup.hex(color))")
            }
            if let highlight = run.style.highlight {
                css.append("background-color:#\(Markup.hex(highlight))")
            }
            if !css.isEmpty {
                html = "<span style=\"\(css.joined(separator: ";"))\">\(html)</span>"
            }
            for (trait, tag) in [(InlineTraits.strikethrough, "s"), (.underline, "u"), (.italic, "i"), (.bold, "b")] where run.style.traits.contains(trait) {
                html = "<\(tag)>\(html)</\(tag)>"
            }
            if let link = run.style.link {
                html = "<a href=\"\(Markup.escape(link))\">\(html)</a>"
            }
            return html
        }.joined()
    }
}
