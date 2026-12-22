import DocCore
import Foundation

extension DocumentEngine {
    var isBlank: Bool {
        order.count == 1 && content(at: 0) == .text(TextBlock())
    }

    @discardableResult
    public func place(_ contents: [BlockContent], at index: Int, level: Int = 0) -> [BlockID] {
        var contents = contents.map { $0.deepened(by: level) }
        guard let first = contents.first else {
            return []
        }
        guard !isBlank else {
            setContent(first, at: 0)
            return [order[0]] + insert(Array(contents.dropFirst()), at: 1)
        }
        contents[0] = first.continuing(index > 0 ? content(at: index - 1) : .divider)
        return insert(contents, at: index)
    }

    @discardableResult
    public func rewrite(_ id: BlockID, with contents: [BlockContent], level: Int = 0) -> [BlockID] {
        guard let index = index(of: id), let first = contents.first else {
            return []
        }
        let old = content(at: index)
        let level = max(level, old.textBlock?.level ?? 0)
        let next = contents.map { $0.deepened(by: level) }
        setContent(first.deepened(by: level).continuing(index > 0 ? content(at: index - 1) : .divider).replacing(old), at: index)
        return [id] + insert(Array(next.dropFirst()), at: index + 1)
    }

    public func remove(_ ids: [BlockID]) {
        for index in Set(ids).compactMap(index).sorted(by: >) {
            remove(index..<index + 1)
        }
    }

    public func move(_ ids: [BlockID], beside anchor: BlockID, after: Bool) {
        var anchor = anchor
        var after = after
        for id in ids {
            guard let from = index(of: id), let to = index(of: anchor) else {
                continue
            }
            move(from, to: after ? (from < to ? to : to + 1) : (from < to ? to - 1 : to))
            anchor = id
            after = true
        }
    }

    public func occurrences(of text: String, in ids: [BlockID]) -> [DocumentRange] {
        let wanted = text.replacingOccurrences(of: "\n", with: StyledText.lineBreak).agentComparable
        guard !wanted.isEmpty else {
            return []
        }
        return ids.compactMap(index).flatMap { index -> [DocumentRange] in
            let content = content(at: index)
            guard !content.isObject else {
                return []
            }
            let text = content.displayText.agentComparable as NSString
            var found: [DocumentRange] = []
            var cursor = 0
            while true {
                let range = text.range(of: wanted, options: .literal, range: NSRange(location: cursor, length: text.length - cursor))
                guard range.location != NSNotFound else {
                    return found
                }
                found.append(DocumentRange(block: index, range.location..<NSMaxRange(range)))
                cursor = NSMaxRange(range)
            }
        }
    }

    @discardableResult
    public func replaceText(_ text: String, with replacement: String, in ids: [BlockID], typographic: Bool = false) -> Int {
        let ranges = occurrences(of: text, in: ids)
        for range in ranges.reversed() {
            let style = writingStyle(in: range)
            let content = StyledText(replacement.replacingOccurrences(of: "\n", with: StyledText.lineBreak), style: style)
            replace(range, with: typographic ? Typography.applied(to: content) : content)
        }
        return ranges.count
    }

    public var fields: [String] {
        var seen: Set<String> = []
        return placeholders.map(label).filter { seen.insert($0).inserted }
    }

    public func fill(_ values: [String: String], typographic: Bool = false) {
        let known = Dictionary(values.sorted { $0.key < $1.key }.map { (Self.fieldKey($0.key), $0.value) }) { first, _ in first }
        for range in placeholders.reversed() {
            if let value = known[Self.fieldKey(label(range))] {
                fill(range, with: value, typographic: typographic)
            }
        }
    }

    public static func fieldKey(_ label: String) -> String {
        label.agentComparable.searchable.trimmingCharacters(in: .whitespaces)
    }

    func writingStyle(in range: DocumentRange) -> InlineStyle {
        inlineStyles(in: range).first?.withoutPlaceholder ?? .plain
    }

    func label(_ range: DocumentRange) -> String {
        (content(at: range.start.block).displayText as NSString).substring(with: NSRange(offsets(in: range, at: range.start.block)))
    }

    func fill(_ range: DocumentRange, with value: String, typographic: Bool) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let content = content(at: range.start.block)
        guard !trimmed.isEmpty else {
            replace(content.wholeLine(around: range), with: StyledText())
            return
        }
        let imported = AgentMarkdown.read(trimmed.replacingOccurrences(of: "\n", with: "  \n"), typographic: typographic).contents
        let isWhole = range.start.offset == 0 && range.end.offset == content.displayLength
        if case let .text(block) = content, isWhole, imported.count > 1, imported.allSatisfy({ $0.imageBlock == nil }) {
            let blocks = imported.map { $0.taking(block) }
            setContent(blocks[0], at: range.start.block)
            insert(Array(blocks.dropFirst()), at: range.start.block + 1)
            return
        }
        let style = writingStyle(in: range)
        var text = StyledText(trimmed.replacingOccurrences(of: "\n", with: StyledText.lineBreak))
        if imported.count == 1, let only = imported[0].textBlock, only.kind == .body {
            text = only.content
        } else if typographic {
            text = Typography.applied(to: text)
        }
        text.restyle(0..<text.count) { run in
            run.traits.formUnion(style.traits)
            run.color = run.color ?? style.color
            run.highlight = run.highlight ?? style.highlight
        }
        replace(range, with: text)
    }
}

extension BlockContent {
    func deepened(by level: Int) -> BlockContent {
        guard level > 0, case var .text(block) = self, block.kind.isList else {
            return self
        }
        block.level = min(block.level + level, TextKind.maximumLevel)
        return .text(block)
    }

    func continuing(_ previous: BlockContent) -> BlockContent {
        guard case var .text(block) = self, block.kind == .numbered, let previous = previous.textBlock, previous.kind == .numbered, previous.level == block.level else {
            return self
        }
        block.start = nil
        return .text(block)
    }

    func replacing(_ old: BlockContent) -> BlockContent {
        switch (self, old) {
        case let (.text(block), .text(previous)):
            var next = previous
            next.become(block.kind)
            next.content = block.content.inheritingColors(from: previous.content)
            next.isChecked = block.isChecked
            next.level = block.level
            next.start = previous.kind == .numbered ? next.start : block.start
            return .text(next)
        case let (.table(table), .table(previous)):
            guard table.columnCount == previous.columnCount else {
                return self
            }
            var next = TableBlock(rows: table.rows, widths: previous.widths)
            for row in 0..<min(table.rowCount, previous.rowCount) {
                for column in table.widths.indices {
                    let position = CellPosition(row: row, column: column)
                    next[position].content = next[position].content.inheritingColors(from: previous[position].content)
                }
            }
            return .table(next)
        default:
            return self
        }
    }

    func taking(_ model: TextBlock) -> BlockContent {
        guard case let .text(block) = self, block.kind == .body else {
            return self
        }
        var next = model
        next.content = block.content
        next.isSubject = false
        return .text(next)
    }

    func wholeLine(around range: DocumentRange) -> DocumentRange {
        guard case let .text(block) = self else {
            return range
        }
        let text = block.content.text as NSString
        let start = range.start.offset
        let end = range.end.offset
        let opens = start == 0 || text.substring(with: NSRange(location: start - 1, length: 1)) == StyledText.lineBreak
        let closes = end == text.length || text.substring(with: NSRange(location: end, length: 1)) == StyledText.lineBreak
        guard opens, closes else {
            return range
        }
        if end < text.length {
            return DocumentRange(block: range.start.block, start..<end + 1)
        }
        return DocumentRange(block: range.start.block, max(start - 1, 0)..<end)
    }
}
