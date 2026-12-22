import Foundation

extension DocumentEngine {
    @discardableResult
    public func delete(_ range: DocumentRange) -> DocumentPosition {
        let range = clamped(range)
        guard !range.isEmpty else {
            return range.start
        }
        guard range.start.block != range.end.block else {
            return deleteInside(range.start.block, range.start.offset..<range.end.offset)
        }
        let first = range.start.block
        let last = range.end.block
        let head = content(at: first)
        let tail = content(at: last)
        if case let .text(lower) = head, case let .text(upper) = tail {
            let keepsUpper = range.start.offset == 0 && (range.end.offset == 0 || range.end.offset < upper.content.count)
            var merged = keepsUpper ? upper : lower
            merged.content = lower.content.slice(0..<range.start.offset)
            merged.content.append(upper.content.slice(range.end.offset..<upper.content.count))
            setContent(.text(merged), at: first)
            remove(first + 1..<last + 1)
            return range.start
        }
        var doomed = Array(first + 1..<last)
        var caret = range.start
        if tail.isObject {
            if range.end.offset > 0 {
                doomed.append(last)
            }
        } else if range.end.offset > 0 {
            clear(last, 0..<range.end.offset)
        }
        switch head {
        case let .text(block):
            if range.start.offset == 0 {
                doomed.append(first)
                caret = DocumentPosition(block: first, offset: 0)
            } else if range.start.offset < block.content.count {
                clear(first, range.start.offset..<block.content.count)
            }
        case .table:
            clear(first, range.start.offset..<head.displayLength)
        default:
            if range.start.offset == 0 {
                doomed.append(first)
            }
        }
        removeBlocks(doomed)
        return clamped(caret)
    }

    func deleteInside(_ index: Int, _ range: Range<Int>) -> DocumentPosition {
        guard !content(at: index).isObject else {
            if order.count == 1 {
                setContent(.text(TextBlock()), at: index)
                return DocumentPosition(block: 0, offset: 0)
            }
            remove(index..<index + 1)
            guard index < order.count else {
                return DocumentPosition(block: index - 1, offset: content(at: index - 1).displayLength)
            }
            return DocumentPosition(block: index, offset: 0)
        }
        clear(index, range)
        return DocumentPosition(block: index, offset: range.lowerBound)
    }

    func removeBlocks(_ indexes: [Int]) {
        for index in indexes.sorted(by: >) {
            remove(index..<index + 1)
        }
    }

    func clear(_ index: Int, _ range: Range<Int>) {
        replaceText(in: index, range, with: StyledText())
    }

    func replaceText(in index: Int, _ range: Range<Int>, with text: StyledText) {
        switch content(at: index) {
        case var .text(block):
            block.content.replace(range, with: text)
            setContent(.text(block), at: index)
        case var .table(table):
            for (offset, piece) in table.cells(in: range).enumerated() {
                table[piece.position].content.replace(piece.range, with: offset == 0 ? text : StyledText())
            }
            setContent(.table(table), at: index)
        case .image, .divider, .pageBreak:
            break
        }
    }

    @discardableResult
    public func replace(_ range: DocumentRange, with text: StyledText) -> DocumentPosition {
        let range = clamped(range)
        if range.start.block == range.end.block, !content(at: range.start.block).isObject {
            replaceText(in: range.start.block, range.start.offset..<range.end.offset, with: text)
            return DocumentPosition(block: range.start.block, offset: range.start.offset + text.count)
        }
        return insert(text, at: delete(range))
    }

    @discardableResult
    public func insert(_ text: StyledText, at position: DocumentPosition) -> DocumentPosition {
        let position = clamped(position)
        guard !text.isEmpty else {
            return position
        }
        if content(at: position.block).isObject {
            return insert([.text(TextBlock(.body, text))], at: position)
        }
        replaceText(in: position.block, position.offset..<position.offset, with: text)
        return DocumentPosition(block: position.block, offset: position.offset + text.count)
    }

    @discardableResult
    public func insert(_ blocks: [BlockContent], at position: DocumentPosition) -> DocumentPosition {
        let position = clamped(position)
        guard let last = blocks.last else {
            return position
        }
        let target = content(at: position.block)
        switch target {
        case .table:
            let lines = blocks.flatMap { block in
                block.textBlock.map { [$0.content] } ?? block.tableBlock?.rows.map { StyledText.joined($0.map(\.content), separator: " ") } ?? []
            }
            return insert(StyledText.joined(lines, separator: StyledText.lineBreak), at: position)
        case .image, .divider, .pageBreak:
            let index = position.block + (position.offset == 0 ? 0 : 1)
            insert(blocks, at: index)
            return DocumentPosition(block: index + blocks.count - 1, offset: last.displayLength)
        case let .text(block):
            if block.content.isEmpty {
                insert(blocks, at: position.block + 1)
                remove(position.block..<position.block + 1)
                return DocumentPosition(block: position.block + blocks.count - 1, offset: last.displayLength)
            }
            var middle = blocks
            var before = block
            before.content = block.content.slice(0..<position.offset)
            let rest = block.content.slice(position.offset..<block.content.count)
            if position.offset > 0, case let .text(first) = blocks[0] {
                before.content.append(first.content)
                middle.removeFirst()
            }
            guard let tail = middle.last else {
                let caret = before.content.count
                before.content.append(rest)
                setContent(.text(before), at: position.block)
                return DocumentPosition(block: position.block, offset: caret)
            }
            var end = tail.displayLength
            if !rest.isEmpty {
                if case var .text(closing) = tail {
                    end = closing.content.count
                    closing.content.append(rest)
                    middle[middle.count - 1] = .text(closing)
                } else {
                    middle.append(.text(block.continuation(rest)))
                    end = 0
                }
            }
            if position.offset > 0 {
                setContent(.text(before), at: position.block)
                insert(middle, at: position.block + 1)
                return DocumentPosition(block: position.block + middle.count, offset: end)
            }
            insert(middle, at: position.block + 1)
            remove(position.block..<position.block + 1)
            return DocumentPosition(block: position.block + middle.count - 1, offset: end)
        }
    }

    @discardableResult
    public func split(at position: DocumentPosition) -> DocumentPosition {
        let position = clamped(position)
        switch content(at: position.block) {
        case .table:
            return insert(StyledText(StyledText.lineBreak), at: position)
        case .image, .divider, .pageBreak:
            let index = position.block + (position.offset == 0 ? 0 : 1)
            insert([.text(TextBlock())], at: index)
            return DocumentPosition(block: position.offset == 0 ? index + 1 : index, offset: 0)
        case let .text(block):
            if block.content.isEmpty, block.kind.isList || block.kind == .quote {
                var plain = block
                plain.become(.body)
                setContent(.text(plain), at: position.block)
                return DocumentPosition(block: position.block, offset: 0)
            }
            var head = block
            head.content = block.content.slice(0..<position.offset)
            var tail = block.continuation(block.content.slice(position.offset..<block.content.count))
            if tail.content.isEmpty, block.kind.isHeading {
                tail.become(.body)
            }
            if head != block {
                setContent(.text(head), at: position.block)
            }
            insert([.text(tail)], at: position.block + 1)
            return DocumentPosition(block: position.block + 1, offset: 0)
        }
    }

    public func format(_ range: DocumentRange, _ change: (inout InlineStyle) -> Void) {
        let range = clamped(range)
        for index in range.blocks {
            let inner = offsets(in: range, at: index)
            let before = content(at: index)
            var after = before
            switch before {
            case var .text(block):
                block.content.restyle(inner, change)
                after = .text(block)
            case var .table(table):
                for piece in table.cells(in: inner) {
                    table[piece.position].content.restyle(piece.range, change)
                }
                after = .table(table)
            case .image, .divider, .pageBreak:
                break
            }
            if after != before {
                setContent(after, at: index)
            }
        }
    }

    public func updateTextBlocks(_ range: DocumentRange, _ change: (inout TextBlock) -> Void) {
        for index in clamped(range).blocks {
            guard case let .text(block) = content(at: index) else {
                continue
            }
            var changed = block
            change(&changed)
            if changed != block {
                setContent(.text(changed), at: index)
            }
        }
    }

    public func align(_ range: DocumentRange, _ alignment: ParagraphAlignment) {
        let range = clamped(range)
        for index in range.blocks {
            let before = content(at: index)
            var after = before
            switch before {
            case var .text(block):
                block.alignment = alignment
                after = .text(block)
            case var .table(table):
                for piece in table.cells(in: offsets(in: range, at: index)) {
                    table[piece.position].alignment = alignment
                }
                after = .table(table)
            case var .image(image):
                image.alignment = alignment
                after = .image(image)
            case .divider, .pageBreak:
                break
            }
            if after != before {
                setContent(after, at: index)
            }
        }
    }

    public func inlineStyles(in range: DocumentRange) -> [InlineStyle] {
        let range = clamped(range)
        return range.blocks.flatMap { index -> [InlineStyle] in
            let inner = offsets(in: range, at: index)
            switch content(at: index) {
            case let .text(block):
                return block.content.slice(inner).runs.map(\.style)
            case let .table(table):
                return table.cells(in: inner).flatMap { table[$0.position].content.slice($0.range).runs.map(\.style) }
            case .image, .divider, .pageBreak:
                return []
            }
        }
    }

    public func typingStyle(at position: DocumentPosition) -> InlineStyle {
        let position = clamped(position)
        let text: StyledText
        let offset: Int
        switch content(at: position.block) {
        case let .text(block):
            text = block.content
            offset = position.offset
        case let .table(table):
            let cell = table.cell(at: position.offset)
            text = table[cell.position].content
            offset = cell.offset
        case .image, .divider, .pageBreak:
            return .plain
        }
        guard !text.isEmpty else {
            return .plain
        }
        var style = text.style(at: max(offset - 1, 0)).withoutPlaceholder
        if offset == 0 || offset == text.count || text.style(at: offset).link != style.link {
            style.link = nil
        }
        return style
    }

    public func fragment(_ range: DocumentRange) -> [BlockContent] {
        let range = clamped(range)
        return range.blocks.compactMap { index -> BlockContent? in
            let inner = offsets(in: range, at: index)
            let content = content(at: index)
            let isWhole = inner == 0..<content.displayLength
            switch content {
            case var .text(block):
                if inner.isEmpty, index == range.end.block, range.start.block != range.end.block {
                    return nil
                }
                block.content = block.content.slice(inner)
                block.isSubject = block.isSubject && isWhole
                return .text(block)
            case let .table(table):
                if isWhole {
                    return content
                }
                let pieces = table.cells(in: inner)
                guard let first = pieces.first, let last = pieces.last else {
                    return nil
                }
                if pieces.count == 1 {
                    return .text(TextBlock(.body, table[first.position].content.slice(first.range)))
                }
                let rows = first.position.row...last.position.row
                let columns = rows.count == 1 ? first.position.column...last.position.column : 0...table.columnCount - 1
                return .table(TableBlock(rows: rows.map { row in columns.map { table.rows[row][$0] } }, widths: columns.map { table.widths[$0] }))
            case .image, .divider, .pageBreak:
                return inner.isEmpty ? nil : content
            }
        }
    }
}
