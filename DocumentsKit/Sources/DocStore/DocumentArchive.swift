import DocCore
import Foundation

public enum DocumentArchive {
    static let magic = Data("DCMT".utf8)
    public static let version: UInt8 = 1

    public enum Failure: Error, Equatable {
        case unrecognized
        case unsupportedVersion(UInt8)
    }

    public static func encode(_ document: TextDocument) throws -> Data {
        let json = try JSONEncoder().encode(document)
        let compressed = try (json as NSData).compressed(using: .lzfse) as Data
        return magic + Data([version]) + compressed
    }

    public static func decode(_ data: Data) throws -> TextDocument {
        guard data.count > magic.count, data.prefix(magic.count) == magic else {
            throw Failure.unrecognized
        }
        let format = data[data.startIndex + magic.count]
        guard format == version else {
            throw Failure.unsupportedVersion(format)
        }
        let body = data.dropFirst(magic.count + 1)
        let json = try (Data(body) as NSData).decompressed(using: .lzfse) as Data
        return try JSONDecoder().decode(TextDocument.self, from: json)
    }
}
