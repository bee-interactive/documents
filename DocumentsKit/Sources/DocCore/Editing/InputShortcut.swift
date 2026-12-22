public enum InputShortcut: Equatable, Sendable {
    case kind(TextKind)
    case divider

    static let prefixes: [String: TextKind] = [
        "#": .title,
        "##": .subtitle,
        "###": .heading,
        "-": .bullet,
        "1.": .numbered,
        "[]": .checkbox,
        ">": .quote,
    ]

    public static func match(_ block: TextBlock, typed: String, caret: Int) -> (shortcut: InputShortcut, length: Int)? {
        guard block.kind == .body || block.kind.isList else {
            return nil
        }
        let head = block.content.text(in: 0..<caret)
        guard head.utf16.count == caret, block.content.slice(0..<caret).spans.isEmpty else {
            return nil
        }
        if typed == "-", head == "---", block.content.count == caret, block.kind == .body {
            return (.divider, caret)
        }
        guard typed == " ", head.hasSuffix(" "), let kind = prefixes[String(head.dropLast())], kind != block.kind else {
            return nil
        }
        return (.kind(kind), caret)
    }
}

extension DocumentEngine {
    @discardableResult
    public func apply(_ shortcut: InputShortcut, length: Int, at index: Int) -> DocumentPosition {
        guard case var .text(block) = content(at: index) else {
            return DocumentPosition(block: index, offset: 0)
        }
        switch shortcut {
        case let .kind(kind):
            block.content.replace(0..<length, with: StyledText())
            block.become(kind)
            setContent(.text(block), at: index)
            return DocumentPosition(block: index, offset: 0)
        case .divider:
            setContent(.divider, at: index)
            return paragraph(after: index)
        }
    }

    @discardableResult
    public func paragraph(after index: Int) -> DocumentPosition {
        if index + 1 >= order.count || content(at: index + 1).textBlock == nil {
            insert([.text(TextBlock())], at: index + 1)
        }
        return DocumentPosition(block: index + 1, offset: 0)
    }

    @discardableResult
    public func insertObject(_ content: BlockContent, at position: DocumentPosition) -> DocumentPosition {
        let position = clamped(position)
        let index: Int
        switch self.content(at: position.block) {
        case let .text(block) where block.content.isEmpty:
            setContent(content, at: position.block)
            index = position.block
        case let .text(block):
            if position.offset == 0 {
                insert([content], at: position.block)
                index = position.block
            } else {
                if position.offset < block.content.count {
                    split(at: position)
                }
                insert([content], at: position.block + 1)
                index = position.block + 1
            }
        default:
            insert([content], at: position.block + 1)
            index = position.block + 1
        }
        if content.tableBlock != nil {
            paragraph(after: index)
            return DocumentPosition(block: index, offset: 0)
        }
        return paragraph(after: index)
    }
}
