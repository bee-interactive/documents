import Foundation

public struct Identifier<Tag>: Hashable, Comparable, Sendable, Codable, CustomStringConvertible {
    public let uuid: UUID

    public init(_ uuid: UUID = UUID()) {
        self.uuid = uuid
    }

    public init(from decoder: any Decoder) throws {
        uuid = try decoder.singleValueContainer().decode(UUID.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(uuid)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.uuid < rhs.uuid
    }

    public var description: String {
        uuid.uuidString
    }
}

public enum DocumentTag {}
public enum BlockTag {}
public enum ImageTag {}

public typealias DocumentID = Identifier<DocumentTag>
public typealias BlockID = Identifier<BlockTag>
public typealias ImageID = Identifier<ImageTag>
