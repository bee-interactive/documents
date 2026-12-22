import Foundation

public struct ImportedDocument: Sendable {
    public var contents: [BlockContent]
    public var images: [ImageID: Data]
    public var format: PageFormat?
    public var font: DocumentFont?
    public var omissions: [String]

    public init(
        contents: [BlockContent] = [],
        images: [ImageID: Data] = [:],
        format: PageFormat? = nil,
        font: DocumentFont? = nil,
        omissions: [String] = []
    ) {
        self.contents = contents
        self.images = images
        self.format = format
        self.font = font
        self.omissions = omissions
    }

    public var isBlank: Bool {
        contents.allSatisfy { content in
            content.textBlock.map { $0.content.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false
        }
    }
}

public enum ImageKind: String, CaseIterable, Sendable {
    case png
    case jpeg
    case gif

    public init?(_ data: Data) {
        let head = Array(data.prefix(4))
        switch head {
        case [0x89, 0x50, 0x4E, 0x47]: self = .png
        case [0x47, 0x49, 0x46, 0x38]: self = .gif
        case _ where head.starts(with: [0xFF, 0xD8, 0xFF]): self = .jpeg
        default: return nil
        }
    }

    public var mimeType: String {
        "image/\(rawValue)"
    }

    public static func size(of data: Data) -> (width: Double, height: Double)? {
        let bytes = [UInt8](data.prefix(1 << 18))
        func big(_ offset: Int) -> Int {
            Int(bytes[offset]) << 8 | Int(bytes[offset + 1])
        }
        switch ImageKind(data) {
        case .png where bytes.count >= 24:
            return (Double(big(16) << 16 | big(18)), Double(big(20) << 16 | big(22)))
        case .gif where bytes.count >= 10:
            return (Double(Int(bytes[7]) << 8 | Int(bytes[6])), Double(Int(bytes[9]) << 8 | Int(bytes[8])))
        case .jpeg:
            var cursor = 2
            while cursor + 9 < bytes.count, bytes[cursor] == 0xFF {
                let marker = bytes[cursor + 1]
                if (0xC0...0xCF).contains(marker), marker != 0xC4, marker != 0xC8, marker != 0xCC {
                    return (Double(big(cursor + 7)), Double(big(cursor + 5)))
                }
                cursor += 2 + big(cursor + 2)
            }
            return nil
        default:
            return nil
        }
    }
}
