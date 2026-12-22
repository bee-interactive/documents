import Foundation

public final class DocumentEngine {
    public internal(set) var document: TextDocument
    public internal(set) var clock: HybridLogicalClock
    public private(set) var order: [BlockID] = []
    var positions: [BlockID: Int] = [:]
    var recording: DocumentEdit?

    public init(document: TextDocument, clock: HybridLogicalClock) {
        self.document = document
        self.clock = clock
        let latest = document.latestStamp
        if latest > clock.latest {
            self.clock.observe(latest)
        }
        reorder()
    }

    func reorder() {
        let live = document.liveOrder
        order = live.isEmpty ? [document.anchorID] : live
        positions = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($0.element, $0.offset) })
    }

    @discardableResult
    public func merge(_ remote: TextDocument) -> MergeOutcome {
        var outcome = MergeOutcome()
        guard remote.id == document.id else {
            return outcome
        }
        let merged = document.merged(with: remote)
        let conflicts = document.conflicts(with: remote)
        outcome.lostHere = conflicts.lostHere
        outcome.lostThere = conflicts.lostThere
        let latest = remote.latestStamp
        if latest > clock.latest {
            clock.observe(latest)
        }
        guard merged != document else {
            return outcome
        }
        outcome.changed = true
        document = merged
        reorder()
        return outcome
    }

    public var contents: [BlockContent] {
        order.map(content)
    }

    public func index(of id: BlockID) -> Int? {
        positions[id]
    }

    public func content(of id: BlockID) -> BlockContent {
        (document.blocks[id]?.content.value).flatMap(\.self) ?? .text(TextBlock())
    }

    public func content(at index: Int) -> BlockContent {
        content(of: order[index])
    }

    public func setContent(_ content: BlockContent, at index: Int) {
        write(content, id: order[index], stamp: clock.tick())
        touch()
    }

    @discardableResult
    public func insert(_ contents: [BlockContent], at index: Int) -> [BlockID] {
        guard !contents.isEmpty else {
            return []
        }
        let stamp = clock.tick()
        if document.blocks[order[0]]?.isLive != true {
            write(content(of: order[0]), id: order[0], stamp: stamp)
        }
        let ids = contents.map { _ in BlockID() }
        let lower = index > 0 ? key(of: order[index - 1]) : nil
        let displaced = lower.map { lower in order[index...].prefix { key(of: $0) == lower } }.map(Array.init) ?? []
        let floor = index + displaced.count < order.count ? key(of: order[index + displaced.count]) : nil
        let upper = document.blocks.values.lazy.map(\.order.value).filter { key in
            (lower.map { key > $0 } ?? true) && (floor.map { key < $0 } ?? true)
        }.min() ?? floor
        let keys = OrderKey.keys(after: lower, before: lower == nil ? floor : upper, count: contents.count + displaced.count, salt: OrderKey.salt(for: clock.node))
        for (id, key) in zip(ids + displaced, keys) {
            remember(id)
            if document.blocks[id] == nil {
                document.blocks[id] = Block(order: Register(key, stamp: stamp), content: VersionedRegister(nil, stamp: stamp))
            } else {
                document.blocks[id]?.order = Register(key, stamp: stamp)
            }
        }
        for (id, content) in zip(ids, contents) {
            write(content, id: id, stamp: stamp)
        }
        reorder()
        touch()
        return ids
    }

    public func remove(_ range: Range<Int>) {
        guard !range.isEmpty else {
            return
        }
        let stamp = clock.tick()
        for id in order[range] {
            write(nil, id: id, stamp: stamp)
        }
        reorder()
        touch()
    }

    public func move(_ index: Int, to target: Int) {
        guard index != target, order.indices.contains(index), order.indices.contains(target) else {
            return
        }
        let id = order[index]
        var rest = order
        rest.remove(at: index)
        let lower = target > 0 ? key(of: rest[target - 1]) : nil
        let displaced = lower.map { lower in rest[target...].prefix { key(of: $0) == lower } }.map(Array.init) ?? []
        let next = target + displaced.count
        let upper = next < rest.count ? key(of: rest[next]) : nil
        let stamp = clock.tick()
        let keys = OrderKey.keys(after: lower, before: upper, count: 1 + displaced.count, salt: OrderKey.salt(for: clock.node))
        for (id, key) in zip([id] + displaced, keys) {
            remember(id)
            document.blocks[id]?.order = Register(key, stamp: stamp)
        }
        reorder()
        touch()
    }

    public func setTitle(_ title: String?) {
        if recording != nil, recording?.title == nil {
            recording?.title = .some(document.title.value)
        }
        document.title = Register(title, stamp: clock.tick())
        touch()
    }

    public func setFormat(_ format: PageFormat) {
        if recording != nil, recording?.format == nil {
            recording?.format = document.format.value
        }
        document.format = Register(format, stamp: clock.tick())
        touch()
    }

    public func setFont(_ font: DocumentFont) {
        if recording != nil, recording?.font == nil {
            recording?.font = document.font.value
        }
        document.font = Register(font, stamp: clock.tick())
        touch()
    }

    public func setTrashed(_ date: Date?) {
        document.trashed = Register(date, stamp: clock.tick())
        touch()
    }

    public func replaceContents(with contents: [BlockContent]) {
        let current = self.contents
        let next = contents.isEmpty ? [BlockContent.text(TextBlock())] : contents
        let head = zip(current, next).prefix { $0 == $1 }.count
        let tail = min(zip(current.reversed(), next.reversed()).prefix { $0 == $1 }.count, min(current.count, next.count) - head)
        let shared = min(current.count, next.count) - head - tail
        for index in head..<head + shared where content(at: index) != next[index] {
            setContent(next[index], at: index)
        }
        if next.count > current.count {
            insert(Array(next[head + shared..<next.count - tail]), at: head + shared)
        } else {
            remove(head + shared..<current.count - tail)
        }
    }

    func key(of id: BlockID) -> String {
        document.blocks[id]?.order.value ?? ""
    }

    func write(_ content: BlockContent?, id: BlockID, stamp: Timestamp) {
        remember(id)
        if document.blocks[id] == nil {
            document.blocks[id] = Block(order: Register(OrderKey.between(nil, nil), stamp: stamp), content: VersionedRegister(content, stamp: stamp))
        } else {
            document.blocks[id]?.content.write(content, stamp: stamp)
        }
    }

    func remember(_ id: BlockID) {
        guard recording != nil, recording?.blocks[id] == nil else {
            return
        }
        let block = document.blocks[id]
        recording?.blocks[id] = BlockState(order: block?.order.value, content: block.flatMap(\.content.value))
    }

    func touch() {
        document.modified = Date()
    }
}
