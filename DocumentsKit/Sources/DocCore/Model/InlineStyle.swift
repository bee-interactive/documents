import Foundation

public struct TextColor: Hashable, Codable, Sendable {
    public let rgb: UInt32

    public init(rgb: UInt32) {
        self.rgb = rgb
    }

    public init(from decoder: any Decoder) throws {
        rgb = try decoder.singleValueContainer().decode(UInt32.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rgb)
    }

    public static let gray = TextColor(rgb: 0xF1F1F3)
    public static let green = TextColor(rgb: 0xE1F4E1)
    public static let yellow = TextColor(rgb: 0xFDF4CB)
    public static let blue = TextColor(rgb: 0xE1EDFD)
    public static let pink = TextColor(rgb: 0xFCE4EC)
    public static let purple = TextColor(rgb: 0xEDE4FA)
    public static let orange = TextColor(rgb: 0xFDE9D6)

    public static let highlights: [TextColor] = [.gray, .green, .yellow, .blue, .pink, .purple, .orange]
    public static let inks: [TextColor] = [
        TextColor(rgb: 0x8E8E93),
        TextColor(rgb: 0xD93B30),
        TextColor(rgb: 0xD9730D),
        TextColor(rgb: 0x3E8E47),
        TextColor(rgb: 0x2F6FD6),
        TextColor(rgb: 0x8A4FD0),
        TextColor(rgb: 0xC2357A),
    ]
}

public struct InlineTraits: OptionSet, Hashable, Codable, Sendable {
    public let rawValue: UInt8

    public init(rawValue: UInt8) {
        self.rawValue = rawValue
    }

    public static let bold = InlineTraits(rawValue: 1)
    public static let italic = InlineTraits(rawValue: 2)
    public static let underline = InlineTraits(rawValue: 4)
    public static let strikethrough = InlineTraits(rawValue: 8)
    public static let placeholder = InlineTraits(rawValue: 16)
}

public struct InlineStyle: Hashable, Codable, Sendable {
    public var traits: InlineTraits
    public var color: TextColor?
    public var highlight: TextColor?
    public var link: String?

    public init(_ traits: InlineTraits = [], color: TextColor? = nil, highlight: TextColor? = nil, link: String? = nil) {
        self.traits = traits
        self.color = color
        self.highlight = highlight
        self.link = link
    }

    enum CodingKeys: String, CodingKey {
        case traits = "t", color = "c", highlight = "h", link = "l"
    }

    public static let plain = InlineStyle()

    public var isPlaceholder: Bool {
        traits.contains(.placeholder)
    }

    public var withoutPlaceholder: InlineStyle {
        var style = self
        style.traits.remove(.placeholder)
        return style
    }
}
