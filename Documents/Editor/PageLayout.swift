import AppKit
import DocCore

final class PageLayout: NSObject, NSTextStorageDelegate {
    struct Rendered {
        let id: BlockID
        var content: BlockContent
        let number: Int?
        let spaceAbove: Double

        func matches(_ other: Rendered) -> Bool {
            number == other.number && spaceAbove == other.spaceAbove && content == other.content
        }
    }

    let storage = NSTextStorage()
    let measurer = NSLayoutManager()
    let manager = PageLayoutManager()
    let ruler: NSTextContainer
    private(set) var containers: [PageContainer] = []
    private(set) var renderer = BlockRenderer()
    private(set) var format = PageFormat.a4
    private(set) var blocks: [Rendered] = []
    private(set) var offsets = [0]
    private(set) var metrics: [BlockMetrics] = []
    private(set) var starts = [PageStart(block: 0, line: 0)]
    private(set) var limits: [Int] = []
    private var isUpdating = false
    private(set) var editedBlock: Int?

    init(isPaper: Bool = false, image: @escaping (ImageID) -> NSImage? = { _ in nil }) {
        ruler = NSTextContainer(size: NSSize(width: PageFormat.a4.contentWidth, height: 1_000_000_000))
        ruler.lineFragmentPadding = 0
        super.init()
        renderer.image = image
        measurer.usesFontLeading = false
        manager.usesFontLeading = false
        manager.isPaper = isPaper
        measurer.addTextContainer(ruler)
        storage.addLayoutManager(measurer)
        storage.addLayoutManager(manager)
        storage.delegate = self
        addPage()
    }

    var pageCount: Int {
        containers.count
    }

    func addPage() {
        let container = PageContainer(width: format.contentWidth)
        containers.append(container)
        manager.addTextContainer(container)
    }

    func update(ids: [BlockID], contents: [BlockContent], format: PageFormat, font: DocumentFont) {
        let numbers = Numbering.numbers(for: contents)
        let next = contents.indices.map { index in
            let followsTable = index > 0 && contents[index - 1].tableBlock != nil
            return Rendered(id: ids[index], content: contents[index], number: numbers[index], spaceAbove: followsTable ? TextKind.spaceAfter : 0)
        }
        if format != self.format || font != renderer.font {
            self.format = format
            renderer.font = font
            renderer.width = format.contentWidth
            ruler.size.width = format.contentWidth
            containers.forEach { $0.size.width = format.contentWidth }
            replace(0..<blocks.count, with: next[...])
        } else {
            apply(next)
        }
        paginate()
    }

    func refresh(where predicate: (BlockContent) -> Bool) {
        for index in blocks.indices.reversed() where predicate(blocks[index].content) {
            replace(index..<index + 1, with: [blocks[index]])
        }
        paginate()
    }

    func apply(_ next: [Rendered]) {
        let head = zip(blocks, next).prefix { $0.id == $1.id }.count
        let limit = min(blocks.count, next.count) - head
        let tail = zip(blocks.reversed(), next.reversed()).prefix { $0.id == $1.id }.prefix(limit).count
        for index in 0..<tail {
            let old = blocks.count - 1 - index
            let new = next[next.count - 1 - index]
            if !blocks[old].matches(new) {
                replace(old..<old + 1, with: [new])
            }
        }
        if head + tail < max(blocks.count, next.count) {
            replace(head..<blocks.count - tail, with: next[head..<next.count - tail])
        }
        for index in (0..<head).reversed() where !blocks[index].matches(next[index]) {
            replace(index..<index + 1, with: [next[index]])
        }
    }

    func replace(_ range: Range<Int>, with next: ArraySlice<Rendered>) {
        let text = NSMutableAttributedString()
        for block in next {
            text.append(renderer.render(block.content, number: block.number, spaceAbove: block.spaceAbove))
        }
        let characters = NSRange(location: offsets[range.lowerBound], length: offsets[range.upperBound] - offsets[range.lowerBound])
        isUpdating = true
        storage.replaceCharacters(in: characters, with: text)
        isUpdating = false
        blocks.replaceSubrange(range, with: next)
        rebuildOffsets()
        let fresh = (range.lowerBound..<range.lowerBound + next.count).map(measure)
        metrics.replaceSubrange(range, with: fresh)
    }

    func rebuildOffsets() {
        offsets = [0]
        offsets.reserveCapacity(blocks.count + 1)
        var total = 0
        for block in blocks {
            total += block.content.displayLength + 1
            offsets.append(total)
        }
    }

    nonisolated func textStorage(_ textStorage: NSTextStorage, didProcessEditing editedMask: NSTextStorageEditActions, range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else {
            return
        }
        MainActor.assumeIsolated {
            shift(at: editedRange.location, by: delta, removed: editedRange.length - delta)
        }
    }

    func shift(at location: Int, by delta: Int, removed: Int) {
        for (index, limit) in limits.enumerated() where limit > location {
            limits[index] = limit >= location + removed ? limit + delta : location
            containers[index].limit = limits[index]
        }
        guard !isUpdating else {
            return
        }
        let index = block(at: location)
        editedBlock = index
        for next in offsets.indices where next > index {
            offsets[next] += delta
        }
    }

    func takeNativeEdit() -> (index: Int, content: BlockContent)? {
        guard let index = editedBlock, index < blocks.count else {
            return nil
        }
        let content = renderer.content(from: storage.attributedSubstring(from: characters(of: index)), like: blocks[index].content)
        return (index, content)
    }

    func finishNativeEdit(at index: Int, content: BlockContent) {
        editedBlock = nil
        blocks[index].content = content
    }

    func isNative(_ range: NSRange, replacement: String) -> Bool {
        let index = block(at: range.location)
        guard index < blocks.count, NSMaxRange(range) < offsets[index + 1], !blocks[index].content.isObject else {
            return false
        }
        let string = storage.string as NSString
        return string.range(of: "\n", range: range).location == NSNotFound
            && !replacement.contains { $0 == "\n" || $0 == "\r" || $0 == "\r\n" || $0 == "\u{2029}" || $0 == "\u{FFFC}" }
    }

    func typingAttributes(_ style: InlineStyle, at location: Int) -> [NSAttributedString.Key: Any] {
        let position = position(at: location)
        let inherited = storage.attributes(at: min(location, storage.length - 1), effectiveRange: nil)
        let paragraph = inherited.filter { $0.key == .paragraphStyle || $0.key == .blockDecoration }
        let attributes: [NSAttributedString.Key: Any]
        switch blocks[position.block].content {
        case let .text(block):
            attributes = renderer.attributes(style, size: block.kind.fontSize, weight: renderer.weight(of: block.kind))
        case let .table(table):
            let isHeader = table.cell(at: position.offset).position.row == 0
            attributes = renderer.attributes(style, size: TextKind.body.fontSize, weight: isHeader ? .semibold : .regular)
        case .image, .divider, .pageBreak:
            attributes = renderer.attributes(style, size: TextKind.body.fontSize, weight: .regular)
        }
        return attributes.merging(paragraph) { $1 }
    }

    func frame(of characters: NSRange) -> (page: Int, rect: NSRect) {
        let page = min(page(at: characters.location), containers.count - 1)
        let visible = NSIntersectionRange(characters, self.characters(onPage: page))
        let location = min(characters.location, storage.length - 1)
        let glyphs = manager.glyphRange(forCharacterRange: NSRange(location: location, length: max(visible.length, 1)), actualCharacterRange: nil)
        return (page, manager.boundingRect(forGlyphRange: glyphs, in: containers[page]))
    }

    func remeasure(_ index: Int) {
        metrics[index] = measure(index)
        paginate()
    }

    func block(at location: Int) -> Int {
        var low = 0
        var high = blocks.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if offsets[middle] <= location {
                low = middle
            } else {
                high = middle - 1
            }
        }
        return max(low, 0)
    }

    func characters(of index: Int) -> NSRange {
        NSRange(location: offsets[index], length: offsets[index + 1] - offsets[index])
    }

    func position(at location: Int) -> DocumentPosition {
        let index = block(at: location)
        return DocumentPosition(block: index, offset: min(location, offsets[index + 1] - 1) - offsets[index])
    }

    func location(of position: DocumentPosition) -> Int {
        guard position.block < blocks.count else {
            return max(storage.length - 1, 0)
        }
        return min(offsets[position.block] + position.offset, offsets[position.block + 1] - 1)
    }

    func range(_ range: NSRange) -> DocumentRange {
        DocumentRange(position(at: range.location), position(at: NSMaxRange(range)))
    }

    func characters(in range: DocumentRange) -> NSRange {
        let start = location(of: range.start)
        return NSRange(location: start, length: location(of: range.end) - start)
    }

    func lineLengths(_ characters: NSRange) -> [Int] {
        let glyphs = measurer.glyphRange(forCharacterRange: characters, actualCharacterRange: nil)
        var lengths: [Int] = []
        measurer.enumerateLineFragments(forGlyphRange: glyphs) { [measurer] _, _, _, line, _ in
            lengths.append(measurer.characterRange(forGlyphRange: line, actualGlyphRange: nil).length)
        }
        return lengths
    }

    func measure(_ index: Int) -> BlockMetrics {
        let range = characters(of: index)
        let above = blocks[index].spaceAbove
        switch blocks[index].content {
        case let .text(block):
            let lengths = lineLengths(range)
            let lines = lengths.enumerated().map { line, length in
                LineMetrics(
                    length: length,
                    before: line == 0 ? block.kind.defaultSpaceBefore + block.spaceBefore + above : 0,
                    height: block.kind.lineHeight,
                    after: line == lengths.count - 1 ? TextKind.spaceAfter : 0
                )
            }
            return BlockMetrics(block.kind.isHeading ? .heading : .paragraph, lines: lines)
        case let .table(table):
            return BlockMetrics(.rows, lines: rows(of: table, from: range.location))
        case let .image(image):
            let shown = image.fitting(width: format.contentWidth, height: .greatestFiniteMagnitude)
            return BlockMetrics(.object, lines: [LineMetrics(length: range.length, before: above, height: shown.height, after: TextKind.spaceAfter)])
        case .divider:
            return BlockMetrics(.object, lines: [LineMetrics(length: range.length, before: above, height: BlockRenderer.ruleHeight, after: TextKind.spaceAfter)])
        case .pageBreak:
            return BlockMetrics(.pageBreak, lines: [LineMetrics(length: range.length, height: 0)])
        }
    }

    func rows(of table: TableBlock, from start: Int) -> [LineMetrics] {
        let string = storage.string as NSString
        var cursor = start
        return (0..<table.rowCount).map { _ in
            var length = 0
            var count = 1
            for _ in 0..<table.columnCount {
                let cell = string.paragraphRange(for: NSRange(location: cursor, length: 0))
                count = max(count, lineLengths(cell).count)
                cursor = NSMaxRange(cell)
                length += cell.length
            }
            return LineMetrics(length: length, height: Double(count) * TextKind.body.lineHeight + BlockRenderer.rowOverhead)
        }
    }

    func paginate() {
        starts = Paginator.pages(metrics, height: format.contentHeight)
        let next = starts.dropFirst().map { start in
            offsets[start.block] + metrics[start.block].lines.prefix(start.line).reduce(0) { $0 + $1.length }
        }
        let changed = zip(limits, next).prefix { $0 == $1 }.count
        guard changed < max(limits.count, next.count) else {
            return
        }
        limits = Array(next)
        while containers.count > limits.count + 1 {
            manager.removeTextContainer(at: containers.count - 1)
            containers.removeLast()
        }
        while containers.count < limits.count + 1 {
            addPage()
        }
        for (index, container) in containers.enumerated() {
            container.limit = index < limits.count ? limits[index] : .max
        }
        for container in containers[min(changed, containers.count - 1)...] {
            manager.textContainerChangedGeometry(container)
        }
    }

    func page(at location: Int) -> Int {
        limits.prefix { $0 <= location }.count
    }

    func characters(onPage page: Int) -> NSRange {
        let start = page == 0 ? 0 : limits[page - 1]
        let end = page < limits.count ? limits[page] : storage.length
        return NSRange(location: start, length: end - start)
    }
}
