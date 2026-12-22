import Foundation

public struct Block: Sendable, Codable, Equatable {
    public var order: Register<String>
    public var content: VersionedRegister<BlockContent?>

    public init(order: Register<String>, content: VersionedRegister<BlockContent?>) {
        self.order = order
        self.content = content
    }

    enum CodingKeys: String, CodingKey {
        case order = "o", content = "c"
    }

    public var isLive: Bool {
        content.value != nil
    }

    public var latestStamp: Timestamp {
        max(order.stamp, content.stamp)
    }
}

public struct TextDocument: Sendable, Equatable, Identifiable {
    public let id: DocumentID
    public var title: Register<String?>
    public internal(set) var created: Date
    public var modified: Date
    public var trashed: Register<Date?>
    public var format: Register<PageFormat>
    public var font: Register<DocumentFont>
    public var blocks: [BlockID: Block]

    public init(
        id: DocumentID = DocumentID(),
        title: String? = nil,
        created: Date = Date(),
        format: PageFormat = .a4,
        font: DocumentFont = .helveticaNeue,
        contents: [BlockContent] = [],
        stamp: Timestamp = .zero,
        fixedIDs: Bool = false
    ) {
        self.id = id
        self.title = Register(title, stamp: stamp)
        self.created = created
        modified = created
        trashed = Register(nil, stamp: stamp)
        self.format = Register(format, stamp: stamp)
        self.font = Register(font, stamp: stamp)
        let contents = contents.isEmpty ? [.text(TextBlock())] : contents
        let keys = OrderKey.keys(after: nil, before: nil, count: contents.count, salt: OrderKey.salt(for: stamp.node))
        var blocks: [BlockID: Block] = [:]
        for (index, content) in contents.enumerated() {
            let blockID = index == 0 || fixedIDs ? Self.blockID(index, in: id) : BlockID()
            blocks[blockID] = Block(order: Register(keys[index], stamp: stamp), content: VersionedRegister(content, stamp: stamp))
        }
        self.blocks = blocks
    }

    struct Slot: Comparable {
        let key: String
        let id: BlockID

        static func < (lhs: Slot, rhs: Slot) -> Bool {
            lhs.key != rhs.key ? lhs.key < rhs.key : lhs.id < rhs.id
        }
    }

    public static func blockID(_ index: Int, in document: DocumentID) -> BlockID {
        var bytes = document.uuid.uuid
        bytes.8 ^= UInt8(truncatingIfNeeded: index >> 8)
        bytes.9 ^= UInt8(truncatingIfNeeded: index)
        return BlockID(UUID(uuid: bytes))
    }

    public var anchorID: BlockID {
        Self.blockID(0, in: id)
    }

    public var liveOrder: [BlockID] {
        var live: [Slot] = []
        for (id, block) in blocks where block.isLive {
            live.append(Slot(key: block.order.value, id: id))
        }
        return live.sorted().map(\.id)
    }

    public var contents: [BlockContent] {
        liveOrder.compactMap { blocks[$0]?.content.value }
    }

    public var images: Set<ImageID> {
        Set(blocks.values.compactMap { $0.content.value?.imageBlock?.image })
    }

    public var displayTitle: String {
        title.value ?? Self.automaticTitle(for: contents)
    }

    public static func automaticTitle(for contents: [BlockContent]) -> String {
        titleSource(in: contents)?.title ?? ""
    }

    public static let titleLimit = 80

    public static func titleSource(in contents: [BlockContent]) -> (index: Int, title: String)? {
        func line(_ block: TextBlock) -> String? {
            guard block.isSubject || block.content.isEmpty || !block.content.style(at: 0).isPlaceholder else {
                return nil
            }
            let lines = block.content.withoutPlaceholders.text.components(separatedBy: StyledText.lineBreak)
            return lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
        }
        if let subject = contents.firstIndex(where: { $0.textBlock?.isSubject == true }) {
            return contents[subject].textBlock.flatMap(line).map { (subject, shortened($0)) }
        }
        for (index, content) in contents.enumerated() {
            if let text = content.textBlock.flatMap(line) {
                return (index, shortened(text))
            }
        }
        return nil
    }

    static func shortened(_ text: String) -> String {
        guard text.count > titleLimit else {
            return text
        }
        let head = text.prefix(titleLimit)
        guard let space = head.lastIndex(of: " ") else {
            return String(head)
        }
        return String(head[..<space])
    }

    public func duplicate(title: String, now: Date = Date(), clock: inout HybridLogicalClock) -> TextDocument {
        let stamp = clock.tick()
        var copy = TextDocument(title: title, created: now, format: format.value, font: font.value, contents: contents, stamp: stamp)
        copy.modified = now
        return copy
    }
}

extension TextDocument: Codable {
    enum CodingKeys: String, CodingKey {
        case id, title, created, modified, trashed, format, font, blocks
    }

    struct Entry: Codable {
        let id: BlockID
        let block: Block

        enum CodingKeys: String, CodingKey {
            case id = "i", block = "b"
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(DocumentID.self, forKey: .id)
        title = try container.decode(Register<String?>.self, forKey: .title)
        created = try container.decode(Date.self, forKey: .created)
        modified = try container.decode(Date.self, forKey: .modified)
        trashed = try container.decode(Register<Date?>.self, forKey: .trashed)
        format = try container.decode(Register<PageFormat>.self, forKey: .format)
        font = try container.decode(Register<DocumentFont>.self, forKey: .font)
        let entries = try container.decode([Entry].self, forKey: .blocks)
        blocks = Dictionary(entries.map { ($0.id, $0.block) }) { $0.merged(with: $1) }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(created, forKey: .created)
        try container.encode(modified, forKey: .modified)
        try container.encode(trashed, forKey: .trashed)
        try container.encode(format, forKey: .format)
        try container.encode(font, forKey: .font)
        try container.encode(blocks.map { Entry(id: $0.key, block: $0.value) }.sorted { $0.id < $1.id }, forKey: .blocks)
    }
}
