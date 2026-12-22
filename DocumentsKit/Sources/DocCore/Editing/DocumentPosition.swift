public struct DocumentPosition: Hashable, Comparable, Sendable {
    public var block: Int
    public var offset: Int

    public init(block: Int, offset: Int) {
        self.block = block
        self.offset = offset
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.block != rhs.block ? lhs.block < rhs.block : lhs.offset < rhs.offset
    }
}

public struct DocumentRange: Hashable, Sendable {
    public var start: DocumentPosition
    public var end: DocumentPosition

    public init(_ first: DocumentPosition, _ second: DocumentPosition) {
        start = min(first, second)
        end = max(first, second)
    }

    public init(_ position: DocumentPosition) {
        start = position
        end = position
    }

    public init(block: Int, _ range: Range<Int>) {
        start = DocumentPosition(block: block, offset: range.lowerBound)
        end = DocumentPosition(block: block, offset: range.upperBound)
    }

    public var isEmpty: Bool {
        start == end
    }

    public var blocks: ClosedRange<Int> {
        start.block...end.block
    }
}

public struct AnchoredRange: Hashable, Sendable {
    public struct Anchor: Hashable, Sendable {
        public let block: BlockID
        public let index: Int
        public let offset: Int
    }

    public let start: Anchor
    public let end: Anchor
}

extension DocumentEngine {
    public func clamped(_ position: DocumentPosition) -> DocumentPosition {
        let block = min(max(position.block, 0), order.count - 1)
        return DocumentPosition(block: block, offset: min(max(position.offset, 0), content(at: block).displayLength))
    }

    public func clamped(_ range: DocumentRange) -> DocumentRange {
        DocumentRange(clamped(range.start), clamped(range.end))
    }

    public func anchor(_ range: DocumentRange) -> AnchoredRange {
        func anchor(_ position: DocumentPosition) -> AnchoredRange.Anchor {
            let position = clamped(position)
            return AnchoredRange.Anchor(block: order[position.block], index: position.block, offset: position.offset)
        }
        return AnchoredRange(start: anchor(range.start), end: anchor(range.end))
    }

    public func resolve(_ range: AnchoredRange) -> DocumentRange {
        func position(_ anchor: AnchoredRange.Anchor) -> DocumentPosition {
            guard let index = index(of: anchor.block) else {
                return clamped(DocumentPosition(block: anchor.index, offset: 0))
            }
            return clamped(DocumentPosition(block: index, offset: anchor.offset))
        }
        return DocumentRange(position(range.start), position(range.end))
    }

    public func offsets(in range: DocumentRange, at index: Int) -> Range<Int> {
        let length = content(at: index).displayLength
        let lower = index == range.start.block ? min(range.start.offset, length) : 0
        let upper = index == range.end.block ? min(range.end.offset, length) : length
        return lower..<max(lower, upper)
    }
}
