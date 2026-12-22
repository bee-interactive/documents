import AppKit
import DocCore

enum RichText {
    static func data(for blocks: [BlockContent], font: DocumentFont) -> Data? {
        let result = NSMutableAttributedString()
        let renderer = BlockRenderer(font: font)
        let numbers = Numbering.numbers(for: blocks)
        for (index, content) in blocks.enumerated() {
            guard !content.isObject else {
                continue
            }
            let text = NSMutableAttributedString(attributedString: renderer.render(content, number: numbers[index]))
            if case let .text(block) = content, block.kind.isList {
                let marker = switch block.kind {
                case .numbered: Numbering.label(numbers[index] ?? 1, level: block.level)
                case .checkbox: block.isChecked ? "☑" : "☐"
                default: "•"
                }
                text.insert(NSAttributedString(string: marker + " ", attributes: text.attributes(at: 0, effectiveRange: nil)), at: 0)
            }
            result.append(text)
        }
        guard result.length > 0 else {
            return nil
        }
        if blocks.count == 1, blocks[0].textBlock != nil {
            result.deleteCharacters(in: NSRange(location: result.length - 1, length: 1))
        }
        let everything = NSRange(location: 0, length: result.length)
        for key in [NSAttributedString.Key.inlineStyle, .blockDecoration] {
            result.removeAttribute(key, range: everything)
        }
        var data: Data?
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            let light = NSMutableAttributedString(attributedString: result)
            for key in [NSAttributedString.Key.foregroundColor, .backgroundColor] {
                result.enumerateAttribute(key, in: everything) { value, range, _ in
                    if let color = (value as? NSColor)?.usingColorSpace(.sRGB) {
                        light.addAttribute(key, value: color, range: range)
                    }
                }
            }
            data = light.rtf(from: everything, documentAttributes: [:])
        }
        return data
    }

    static func read(_ data: Data) -> ImportedDocument? {
        NSAttributedString(rtf: data, documentAttributes: nil).map(read)
    }

    static func read(_ text: NSAttributedString) -> ImportedDocument {
        var result = ImportedDocument()
        let string = text.string as NSString
        let base = bodySize(of: text)
        var table: (frame: NSTextTable, cells: [CellPosition: [StyledText]])?
        var cursor = 0
        func closeTable() {
            guard let open = table else {
                return
            }
            let rows = (open.cells.keys.map(\.row).max() ?? 0) + 1
            let columns = max(open.frame.numberOfColumns, (open.cells.keys.map(\.column).max() ?? 0) + 1)
            result.contents.append(.table(TableBlock(rows: (0..<rows).map { row in
                (0..<columns).map { TableCell(.joined(open.cells[CellPosition(row: row, column: $0)] ?? [], separator: StyledText.lineBreak)) }
            }).withPlainHeader))
            table = nil
        }
        while cursor < string.length {
            let paragraph = string.paragraphRange(for: NSRange(location: cursor, length: 0))
            cursor = NSMaxRange(paragraph)
            let content = NSRange(location: paragraph.location, length: paragraph.length - (string.substring(with: paragraph).last?.isNewline == true ? 1 : 0))
            let style = text.attribute(.paragraphStyle, at: paragraph.location, effectiveRange: nil) as? NSParagraphStyle
            if let cell = style?.textBlocks.compactMap({ $0 as? NSTextTableBlock }).first {
                if table?.frame !== cell.table {
                    closeTable()
                    table = (cell.table, [:])
                }
                table?.cells[CellPosition(row: cell.startingRow, column: cell.startingColumn), default: []].append(styled(text, in: content, isHeading: false))
                continue
            }
            closeTable()
            append(text, content: content, style: style, base: base, to: &result)
        }
        closeTable()
        return result
    }

    static func append(_ text: NSAttributedString, content: NSRange, style: NSParagraphStyle?, base: Double, to result: inout ImportedDocument) {
        let font = content.length > 0 ? text.attribute(.font, at: content.location, effectiveRange: nil) as? NSFont : nil
        let ratio = (font.map { Double($0.pointSize) } ?? base) / base
        let level = style?.headerLevel ?? 0
        var block = TextBlock(.body)
        if level > 0 || ratio >= 1.15 {
            block.kind = level == 1 || (level == 0 && ratio >= 1.7) ? .title : level == 2 || (level == 0 && ratio >= 1.3) ? .subtitle : .heading
        }
        switch style?.alignment {
        case .center: block.alignment = .center
        case .right: block.alignment = .right
        default: break
        }
        var words = styled(text, in: content, isHeading: block.kind.isHeading)
        if let lists = style?.textLists, let list = lists.last {
            let format = list.markerFormat.rawValue
            let isBullet = ["{disc}", "{circle}", "{square}", "{hyphen}", "{box}", "{check}", "{diamond}"].contains { format.contains($0) } || !format.contains("{")
            block = TextBlock(isBullet ? .bullet : .numbered, level: min(lists.count - 1, TextKind.maximumLevel))
            if let marker = words.text.range(of: "^\\t?[^\\t]{1,8}\\t", options: .regularExpression) {
                words = words.slice(words.text[marker].utf16.count..<words.count)
            }
        }
        for (index, piece) in words.components(separatedBy: "\u{0C}").enumerated() {
            if index > 0 {
                result.contents.append(.pageBreak)
            }
            if index == 0 || !piece.isEmpty {
                block.content = piece
                result.contents.append(.text(block))
            }
        }
    }

    static func bodySize(of text: NSAttributedString) -> Double {
        var lengths: [Double: Int] = [:]
        text.enumerateAttribute(.font, in: NSRange(location: 0, length: text.length)) { value, range, _ in
            if let font = value as? NSFont {
                lengths[font.pointSize, default: 0] += range.length
            }
        }
        return lengths.max { $0.value < $1.value }?.key ?? 12
    }

    static func styled(_ text: NSAttributedString, in range: NSRange, isHeading: Bool) -> StyledText {
        var result = StyledText()
        text.enumerateAttributes(in: range) { attributes, run, _ in
            var style = InlineStyle.plain
            if let font = attributes[.font] as? NSFont {
                let traits = font.fontDescriptor.symbolicTraits
                if traits.contains(.bold), !isHeading {
                    style.traits.insert(.bold)
                }
                if traits.contains(.italic) {
                    style.traits.insert(.italic)
                }
            }
            let target = (attributes[.link] as? URL)?.absoluteString ?? attributes[.link] as? String
            style.link = target.flatMap(DocumentController.normalizedLink)
            if (attributes[.underlineStyle] as? Int ?? 0) != 0, style.link == nil {
                style.traits.insert(.underline)
            }
            if (attributes[.strikethroughStyle] as? Int ?? 0) != 0 {
                style.traits.insert(.strikethrough)
            }
            let characters = (text.string as NSString).substring(with: run).replacingOccurrences(of: BlockContent.objectCharacter, with: "")
            result.append(StyledText(characters, style: style))
        }
        return result
    }
}
