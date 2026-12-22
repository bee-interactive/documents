public struct LineMetrics: Hashable, Sendable {
    public var length: Int
    public var before: Double
    public var height: Double
    public var after: Double

    public init(length: Int, before: Double = 0, height: Double, after: Double = 0) {
        self.length = length
        self.before = before
        self.height = height
        self.after = after
    }
}

public struct BlockMetrics: Hashable, Sendable {
    public enum Flow: Hashable, Sendable {
        case paragraph
        case heading
        case rows
        case object
        case pageBreak
    }

    public var flow: Flow
    public var lines: [LineMetrics]

    public init(_ flow: Flow, lines: [LineMetrics]) {
        self.flow = flow
        self.lines = lines
    }

    public var length: Int {
        lines.reduce(0) { $0 + $1.length }
    }
}

public struct PageStart: Hashable, Sendable {
    public let block: Int
    public let line: Int

    public init(block: Int, line: Int) {
        self.block = block
        self.line = line
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.block != rhs.block ? lhs.block < rhs.block : lhs.line < rhs.line
    }
}

public enum Paginator {
    static let tolerance = 0.01

    public static func pages(_ blocks: [BlockMetrics], height: Double) -> [PageStart] {
        var pages = [PageStart(block: 0, line: 0)]
        var block = 0
        var line = 0
        var used = 0.0
        while block < blocks.count {
            let metrics = blocks[block]
            guard line < metrics.lines.count else {
                if metrics.flow == .pageBreak, block + 1 < blocks.count {
                    pages.append(PageStart(block: block + 1, line: 0))
                    used = 0
                }
                block += 1
                line = 0
                continue
            }
            let current = metrics.lines[line]
            let page = pages[pages.count - 1]
            let isFirst = page == PageStart(block: block, line: line)
            let needed = (isFirst ? 0 : current.before) + current.height
            if isFirst || used + needed <= height + tolerance {
                used += needed + current.after
                line += 1
                continue
            }
            let next = start(blocks, at: PageStart(block: block, line: line), page: page)
            pages.append(next)
            block = next.block
            line = next.line
            used = 0
        }
        return pages
    }

    static func start(_ blocks: [BlockMetrics], at natural: PageStart, page: PageStart) -> PageStart {
        let metrics = blocks[natural.block]
        var line = natural.line
        switch metrics.flow {
        case .paragraph, .heading:
            if metrics.flow == .heading {
                line = 0
            }
            if line > 0, line == metrics.lines.count - 1 {
                line -= 1
            }
            if line == 1 {
                line = 0
            }
        case .rows:
            if line == 1 {
                line = 0
            }
        case .object, .pageBreak:
            break
        }
        var block = natural.block
        if line == 0 {
            while block > page.block, blocks[block - 1].flow == .heading {
                block -= 1
            }
        }
        let start = PageStart(block: block, line: line)
        if page < start {
            return start
        }
        let whole = PageStart(block: natural.block, line: line)
        return page < whole ? whole : natural
    }
}
