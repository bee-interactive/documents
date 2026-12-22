import Foundation

public enum MarkdownWriter {
    static let pageBreak = "<div style=\"page-break-after: always\"></div>"
    static let separator = "<!-- -->"

    public static func markdown(for contents: [BlockContent], images: (ImageID) -> Data? = { _ in nil }) -> String {
        let numbers = Numbering.numbers(for: contents)
        var output = ""
        var definitions: [(id: ImageID, data: String)] = []
        var previous: TextBlock?
        for (index, content) in contents.enumerated() {
            var piece: String
            var separation = "\n\n"
            switch content {
            case let .text(block):
                guard !block.content.withoutPlaceholders.text.trimmingCharacters(in: .whitespaces).isEmpty || block.kind.isList else {
                    previous = nil
                    continue
                }
                piece = paragraph(block, number: numbers[index])
                if let previous, block.kind.isList, previous.kind.isList {
                    let restarts = block.kind == .numbered && numbers[index] == 1 && previous.kind == .numbered && block.level <= previous.level
                    separation = restarts && block.level == previous.level ? "\n\n\(separator)\n\n" : "\n"
                }
                previous = block
            case let .table(table):
                piece = self.table(table)
                previous = nil
            case let .image(image):
                previous = nil
                guard let data = images(image.image), let kind = ImageKind(data) else {
                    piece = escape(image.name)
                    break
                }
                let known = definitions.firstIndex { $0.id == image.image }
                if known == nil {
                    definitions.append((image.image, "data:\(kind.mimeType);base64,\(data.base64EncodedString())"))
                }
                piece = "![\(escape(image.name))][image-\((known ?? definitions.count - 1) + 1)]"
            case .divider:
                piece = "---"
                previous = nil
            case .pageBreak:
                piece = pageBreak
                previous = nil
            }
            output += (output.isEmpty || piece.isEmpty ? "" : separation) + piece
        }
        for (index, definition) in definitions.enumerated() {
            output += (index == 0 ? "\n\n" : "\n") + "[image-\(index + 1)]: \(definition.data)"
        }
        return output + "\n"
    }

    public static func fragment(_ content: BlockContent, number: Int? = nil) -> String {
        switch content {
        case let .text(block): paragraph(block, number: number)
        case let .table(table): self.table(table)
        case let .image(image): "![\(escape(image.name))]"
        case .divider: "---"
        case .pageBreak: pageBreak
        }
    }

    static func paragraph(_ block: TextBlock, number: Int?) -> String {
        let indentation = String(repeating: "    ", count: block.level)
        func body(_ lineBreak: String) -> String {
            guarded(inline(block.content, lineBreak: lineBreak))
        }
        switch block.kind {
        case .title: return "# " + inline(block.content, lineBreak: " ")
        case .subtitle: return "## " + inline(block.content, lineBreak: " ")
        case .heading: return "### " + inline(block.content, lineBreak: " ")
        case .body: return body("  \n")
        case .quote: return "> " + body("  \n> ")
        case .bullet: return indentation + "- " + body("  \n\(indentation)  ")
        case .checkbox: return indentation + (block.isChecked ? "- [x] " : "- [ ] ") + body("  \n\(indentation)  ")
        case .numbered: return indentation + "\(number ?? 1). " + body("  \n\(indentation)   ")
        }
    }

    static func table(_ table: TableBlock) -> String {
        var lines = table.rows.map { row in
            "| " + row.map { inline($0.content, lineBreak: "<br>").replacingOccurrences(of: "|", with: "\\|") }.joined(separator: " | ") + " |"
        }
        let rule = table.rows[0].map { cell in
            switch cell.alignment {
            case .left: "---"
            case .center: ":---:"
            case .right: "---:"
            }
        }
        lines.insert("| " + rule.joined(separator: " | ") + " |", at: 1)
        return lines.joined(separator: "\n")
    }

    static func inline(_ content: StyledText, lineBreak: String) -> String {
        let content = content.withoutPlaceholders
        return content.runs.map { run in
            let text = content.text(in: run.range)
            let core = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !core.isEmpty, let range = text.range(of: core) else {
                return text.replacingOccurrences(of: StyledText.lineBreak, with: lineBreak)
            }
            var piece = escape(core)
            for (trait, open, close) in [(InlineTraits.underline, "<u>", "</u>"), (.strikethrough, "~~", "~~"), (.italic, "*", "*"), (.bold, "**", "**")] where run.style.traits.contains(trait) {
                piece = open + piece + close
            }
            if let link = run.style.link {
                piece = "[\(piece)](\(link.replacingOccurrences(of: "[()]", with: "\\\\$0", options: .regularExpression).replacingOccurrences(of: " ", with: "%20")))"
            }
            return (text[..<range.lowerBound] + piece + text[range.upperBound...]).replacingOccurrences(of: StyledText.lineBreak, with: lineBreak)
        }.joined()
    }

    static func escape(_ text: String) -> String {
        var result = ""
        for character in text {
            if "\\`*_[]<~".contains(character) {
                result.append("\\")
            }
            result.append(character)
        }
        return result
    }

    static func guarded(_ line: String) -> String {
        if line.range(of: "^(#{1,6}|[-+>]|-{3,})( |$)", options: .regularExpression) != nil || line.hasPrefix("---") || line.hasPrefix("===") {
            return "\\" + line
        }
        if let range = line.range(of: "^[0-9]{1,9}(?=[.)]( |$))", options: .regularExpression) {
            return line[range] + "\\" + line[range.upperBound...]
        }
        return line
    }
}
