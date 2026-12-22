import AppKit
import DocCore

nonisolated final class InlineStyleBox: NSObject {
    let style: InlineStyle

    init(_ style: InlineStyle) {
        self.style = style
    }

    override func isEqual(_ object: Any?) -> Bool {
        (object as? InlineStyleBox)?.style == style
    }

    override var hash: Int {
        style.hashValue
    }
}

nonisolated final class BlockDecoration: NSObject {
    let kind: TextKind
    let level: Int
    let label: String?
    let isChecked: Bool

    init(_ block: TextBlock, number: Int?) {
        kind = block.kind
        level = block.level
        label = number.map { Numbering.label($0, level: block.level) }
        isChecked = block.isChecked
    }

    override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? BlockDecoration else {
            return false
        }
        return kind == other.kind && level == other.level && label == other.label && isChecked == other.isChecked
    }

    override var hash: Int {
        var hasher = Hasher()
        hasher.combine(kind)
        hasher.combine(level)
        hasher.combine(label)
        hasher.combine(isChecked)
        return hasher.finalize()
    }
}

nonisolated extension NSAttributedString.Key {
    static let inlineStyle = NSAttributedString.Key("DocumentsInlineStyle")
    static let blockDecoration = NSAttributedString.Key("DocumentsBlockDecoration")
}

struct BlockRenderer {
    nonisolated static let step = 18.0
    static let cellPadding = 5.0
    static let cellBorder = 0.5
    static let ruleHeight = TextKind.body.lineHeight

    var font = DocumentFont.helveticaNeue
    var width = PageFormat.a4.contentWidth
    var image: (ImageID) -> NSImage? = { _ in nil }

    static var rowOverhead: Double {
        cellPadding * 2 + cellBorder * 2
    }

    func weight(of kind: TextKind) -> TextFace.Weight {
        switch kind {
        case .title: .bold
        case .subtitle, .heading: .semibold
        default: .regular
        }
    }

    func attributes(_ style: InlineStyle, size: Double, weight: TextFace.Weight) -> [NSAttributedString.Key: Any] {
        let isBold = style.traits.contains(.bold)
        let face = TextFace(font: font, size: size, weight: isBold ? .bold : weight, isItalic: style.traits.contains(.italic))
        var attributes: [NSAttributedString.Key: Any] = [.font: face.resolved, .foregroundColor: Swatches.ink(style.color)]
        if style != .plain {
            attributes[.inlineStyle] = InlineStyleBox(style)
        }
        if style.traits.contains(.underline) || style.link != nil {
            attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        if style.traits.contains(.strikethrough) {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
        }
        if let highlight = style.highlight {
            attributes[.backgroundColor] = Swatches.highlight(highlight)
        }
        if style.link != nil, style.color == nil {
            attributes[.foregroundColor] = Palette.accent
        }
        if style.isPlaceholder {
            attributes[.foregroundColor] = Palette.placeholderText
        }
        return attributes
    }

    func append(_ content: StyledText, to result: NSMutableAttributedString, size: Double, weight: TextFace.Weight, paragraph: [NSAttributedString.Key: Any]) {
        for run in content.runs {
            let attributes = attributes(run.style, size: size, weight: weight).merging(paragraph) { $1 }
            result.append(NSAttributedString(string: content.text(in: run.range), attributes: attributes))
        }
        result.append(NSAttributedString(string: "\n", attributes: attributes(.plain, size: size, weight: weight).merging(paragraph) { $1 }))
    }

    func render(_ content: BlockContent, number: Int? = nil, spaceAbove: Double = 0) -> NSAttributedString {
        let result = NSMutableAttributedString()
        switch content {
        case let .text(block):
            let paragraph: [NSAttributedString.Key: Any] = [.paragraphStyle: paragraphStyle(block, spaceAbove: spaceAbove), .blockDecoration: BlockDecoration(block, number: number)]
            append(block.content, to: result, size: block.kind.fontSize, weight: weight(of: block.kind), paragraph: paragraph)
        case let .table(table):
            render(table, into: result)
        case let .image(block):
            let shown = block.fitting(width: width, height: .greatestFiniteMagnitude)
            let cell = ImageCell(size: NSSize(width: shown.width, height: shown.height), image: image(block.image), name: block.name)
            appendObject(cell, height: shown.height, alignment: block.alignment, spaceAbove: spaceAbove, to: result)
        case .divider:
            appendObject(RuleCell(size: NSSize(width: width, height: Self.ruleHeight)), height: Self.ruleHeight, alignment: .left, spaceAbove: spaceAbove, to: result)
        case .pageBreak:
            appendObject(PageBreakCell(size: NSSize(width: width, height: Self.ruleHeight)), height: Self.ruleHeight, alignment: .left, spaceAbove: spaceAbove, to: result)
        }
        return result
    }

    func paragraphStyle(_ block: TextBlock, spaceAbove: Double = 0) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = block.alignment.textAlignment
        style.minimumLineHeight = block.kind.lineHeight
        style.maximumLineHeight = block.kind.lineHeight
        style.paragraphSpacing = TextKind.spaceAfter
        style.paragraphSpacingBefore = block.kind.defaultSpaceBefore + block.spaceBefore + spaceAbove
        let indent = indent(of: block)
        style.headIndent = indent
        style.firstLineHeadIndent = indent
        style.tabStops = []
        style.defaultTabInterval = Self.step * 2
        style.lineBreakStrategy = []
        return style
    }

    func indent(of block: TextBlock) -> Double {
        if block.kind.isList {
            return Self.step * Double(block.level + 1)
        }
        return min(block.indent, width - 72) + (block.kind == .quote ? Self.step : 0)
    }

    func render(_ table: TableBlock, into result: NSMutableAttributedString) {
        let frame = NSTextTable()
        frame.numberOfColumns = table.columnCount
        frame.layoutAlgorithm = .fixedLayoutAlgorithm
        frame.collapsesBorders = true
        frame.setContentWidth(100, type: .percentageValueType)
        let widths = columnWidths(of: table)
        for (row, cells) in table.rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                let block = NSTextTableBlock(table: frame, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
                block.setContentWidth(widths[column], type: .absoluteValueType)
                block.setWidth(Self.cellPadding, type: .absoluteValueType, for: .padding)
                block.setWidth(Self.cellBorder, type: .absoluteValueType, for: .border)
                block.setBorderColor(Palette.tableBorder)
                block.verticalAlignment = .topAlignment
                if row == 0 {
                    block.backgroundColor = Palette.tableHeader
                }
                let style = NSMutableParagraphStyle()
                style.textBlocks = [block]
                style.alignment = cell.alignment.textAlignment
                style.minimumLineHeight = TextKind.body.lineHeight
                style.maximumLineHeight = TextKind.body.lineHeight
                style.lineBreakStrategy = []
                append(cell.content, to: result, size: TextKind.body.fontSize, weight: row == 0 ? .semibold : .regular, paragraph: [.paragraphStyle: style])
            }
        }
    }

    func columnWidths(of table: TableBlock) -> [Double] {
        let overhead = Self.cellPadding * 2 + Self.cellBorder
        let available = width - Self.cellBorder - overhead * Double(table.columnCount)
        return table.widths.map { max($0 * width - overhead, 8) }.map { $0 * min(1, available / max(table.widths.reduce(0) { $0 + max($1 * width - overhead, 8) }, 1)) }
    }

    func appendObject(_ cell: NSTextAttachmentCell, height: Double, alignment: ParagraphAlignment, spaceAbove: Double, to result: NSMutableAttributedString) {
        let attachment = NSTextAttachment()
        attachment.attachmentCell = cell
        let style = NSMutableParagraphStyle()
        style.alignment = alignment.textAlignment
        style.minimumLineHeight = height
        style.maximumLineHeight = height
        style.paragraphSpacing = TextKind.spaceAfter
        style.paragraphSpacingBefore = spaceAbove
        let attributes: [NSAttributedString.Key: Any] = [.font: TextFace(font: font, size: 1).resolved, .paragraphStyle: style]
        result.append(NSAttributedString(string: BlockContent.objectCharacter + "\n", attributes: attributes))
        result.addAttribute(.attachment, value: attachment, range: NSRange(location: result.length - 2, length: 1))
    }

    func content(from text: NSAttributedString, like content: BlockContent) -> BlockContent {
        switch content {
        case var .text(block):
            block.content = Self.styledText(text, in: NSRange(location: 0, length: max(text.length - 1, 0)))
            return .text(block)
        case var .table(table):
            let string = text.string as NSString
            var cursor = 0
            for row in 0..<table.rowCount {
                for column in 0..<table.columnCount where cursor < string.length {
                    let end = string.range(of: "\n", range: NSRange(location: cursor, length: string.length - cursor)).location
                    guard end != NSNotFound else {
                        return .table(table)
                    }
                    table[CellPosition(row: row, column: column)].content = Self.styledText(text, in: NSRange(location: cursor, length: end - cursor))
                    cursor = end + 1
                }
            }
            return .table(table)
        case .image, .divider, .pageBreak:
            return content
        }
    }

    static func styledText(_ text: NSAttributedString, in range: NSRange) -> StyledText {
        var spans: [StyleSpan] = []
        text.enumerateAttribute(.inlineStyle, in: range) { value, run, _ in
            if let box = value as? InlineStyleBox {
                spans.append(StyleSpan(start: run.location - range.location, length: run.length, style: box.style))
            }
        }
        return StyledText((text.string as NSString).substring(with: range), spans: spans)
    }
}

extension ParagraphAlignment {
    var textAlignment: NSTextAlignment {
        switch self {
        case .left: .left
        case .center: .center
        case .right: .right
        }
    }
}
