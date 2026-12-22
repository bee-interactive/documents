import Foundation

public enum TextKind: String, Codable, Sendable, CaseIterable {
    case title
    case subtitle
    case heading
    case body
    case quote
    case bullet
    case numbered
    case checkbox

    public var isHeading: Bool {
        self == .title || self == .subtitle || self == .heading
    }

    public var isList: Bool {
        self == .bullet || self == .numbered || self == .checkbox
    }

    public var fontSize: Double {
        switch self {
        case .title: 24
        case .subtitle: 16
        case .heading: 13
        default: 11
        }
    }

    public var lineHeight: Double {
        switch self {
        case .title: fontSize * 1.2
        case .subtitle: fontSize * 1.25
        case .heading: fontSize * 1.3
        default: fontSize * 1.35
        }
    }

    public var defaultSpaceBefore: Double {
        switch self {
        case .subtitle: 12
        case .heading: 8
        default: 0
        }
    }

    public static let spaceAfter = 6.0
    public static let maximumLevel = 3
}

public enum ParagraphAlignment: String, Codable, Sendable, CaseIterable {
    case left
    case center
    case right
}

public struct TextBlock: Hashable, Codable, Sendable {
    public var kind: TextKind
    public var content: StyledText
    public var alignment: ParagraphAlignment
    public var indent: Double
    public var spaceBefore: Double
    public var level: Int
    public var isChecked: Bool
    public var start: Int?
    public var isSubject: Bool

    public init(
        _ kind: TextKind = .body,
        _ content: StyledText = "",
        alignment: ParagraphAlignment = .left,
        indent: Double = 0,
        spaceBefore: Double = 0,
        level: Int = 0,
        isChecked: Bool = false,
        start: Int? = nil,
        isSubject: Bool = false
    ) {
        self.kind = kind
        self.content = content
        self.alignment = alignment
        self.indent = indent
        self.spaceBefore = spaceBefore
        self.level = level
        self.isChecked = isChecked
        self.start = start
        self.isSubject = isSubject
    }

    enum CodingKeys: String, CodingKey {
        case kind = "k", content = "c", alignment = "a", indent = "i", spaceBefore = "b", level = "l", isChecked = "x", start = "n", isSubject = "o"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(
            container.decode(TextKind.self, forKey: .kind),
            container.decode(StyledText.self, forKey: .content),
            alignment: container.decodeIfPresent(ParagraphAlignment.self, forKey: .alignment) ?? .left,
            indent: container.decodeIfPresent(Double.self, forKey: .indent) ?? 0,
            spaceBefore: container.decodeIfPresent(Double.self, forKey: .spaceBefore) ?? 0,
            level: container.decodeIfPresent(Int.self, forKey: .level) ?? 0,
            isChecked: container.decodeIfPresent(Bool.self, forKey: .isChecked) ?? false,
            start: container.decodeIfPresent(Int.self, forKey: .start),
            isSubject: container.decodeIfPresent(Bool.self, forKey: .isSubject) ?? false
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        try container.encode(content, forKey: .content)
        if alignment != .left {
            try container.encode(alignment, forKey: .alignment)
        }
        if indent != 0 {
            try container.encode(indent, forKey: .indent)
        }
        if spaceBefore != 0 {
            try container.encode(spaceBefore, forKey: .spaceBefore)
        }
        if level != 0 {
            try container.encode(level, forKey: .level)
        }
        if isChecked {
            try container.encode(isChecked, forKey: .isChecked)
        }
        try container.encodeIfPresent(start, forKey: .start)
        if isSubject {
            try container.encode(isSubject, forKey: .isSubject)
        }
    }

    public mutating func become(_ kind: TextKind) {
        guard kind != self.kind else {
            return
        }
        if !kind.isList {
            level = 0
        } else {
            indent = 0
        }
        isChecked = false
        start = nil
        self.kind = kind
    }

    public func continuation(_ content: StyledText) -> TextBlock {
        var next = self
        next.content = content
        next.isChecked = false
        next.start = nil
        next.spaceBefore = 0
        next.isSubject = false
        return next
    }
}

public struct ImageBlock: Hashable, Codable, Sendable {
    public var image: ImageID
    public var width: Double
    public var height: Double
    public var alignment: ParagraphAlignment
    public var name: String

    public init(image: ImageID, width: Double, height: Double, alignment: ParagraphAlignment = .left, name: String = "") {
        self.image = image
        self.width = width
        self.height = height
        self.alignment = alignment
        self.name = name
    }

    public static let minimumWidth = 24.0

    public func fitting(width limit: Double, height ceiling: Double) -> ImageBlock {
        guard width > 0, height > 0 else {
            return self
        }
        return scaled(by: min(1, limit / width, ceiling / height))
    }

    public func resized(toWidth target: Double, limit: Double, ceiling: Double) -> ImageBlock {
        guard width > 0, height > 0 else {
            return self
        }
        return scaled(by: max(target, Self.minimumWidth) / width).fitting(width: limit, height: ceiling)
    }

    func scaled(by factor: Double) -> ImageBlock {
        var copy = self
        copy.width = width * factor
        copy.height = height * factor
        return copy
    }
}

public enum BlockContent: Hashable, Sendable {
    case text(TextBlock)
    case table(TableBlock)
    case image(ImageBlock)
    case divider
    case pageBreak

    public static let objectCharacter = "\u{FFFC}"

    public var textBlock: TextBlock? {
        guard case let .text(block) = self else {
            return nil
        }
        return block
    }

    public var tableBlock: TableBlock? {
        guard case let .table(block) = self else {
            return nil
        }
        return block
    }

    public var imageBlock: ImageBlock? {
        guard case let .image(block) = self else {
            return nil
        }
        return block
    }

    public var isObject: Bool {
        textBlock == nil && tableBlock == nil
    }

    public var displayText: String {
        switch self {
        case let .text(block): block.content.text
        case let .table(table): table.displayText
        case .image, .divider, .pageBreak: Self.objectCharacter
        }
    }

    public var displayLength: Int {
        switch self {
        case let .text(block): block.content.count
        case let .table(table): table.displayLength
        case .image, .divider, .pageBreak: 1
        }
    }

    public var readableText: String {
        switch self {
        case let .text(block): block.content.withoutPlaceholders.text
        case let .table(table): table.rows.map { $0.map(\.content.text).filter { !$0.isEmpty }.joined(separator: " ") }.joined(separator: "\n")
        case .image, .divider, .pageBreak: ""
        }
    }
}

extension BlockContent: Codable {
    enum CodingKeys: String, CodingKey {
        case type = "y", value = "v"
    }

    enum Tag: String, Codable {
        case text, table, image, divider, pageBreak
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Tag.self, forKey: .type) {
        case .text: self = try .text(container.decode(TextBlock.self, forKey: .value))
        case .table: self = try .table(container.decode(TableBlock.self, forKey: .value))
        case .image: self = try .image(container.decode(ImageBlock.self, forKey: .value))
        case .divider: self = .divider
        case .pageBreak: self = .pageBreak
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case let .text(block):
            try container.encode(Tag.text, forKey: .type)
            try container.encode(block, forKey: .value)
        case let .table(table):
            try container.encode(Tag.table, forKey: .type)
            try container.encode(table, forKey: .value)
        case let .image(image):
            try container.encode(Tag.image, forKey: .type)
            try container.encode(image, forKey: .value)
        case .divider:
            try container.encode(Tag.divider, forKey: .type)
        case .pageBreak:
            try container.encode(Tag.pageBreak, forKey: .type)
        }
    }
}
