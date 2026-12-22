import Compression
import Foundation

public enum ImportError: Error, Equatable, Sendable {
    case unreadable
    case empty
}

struct ZipArchive {
    struct Entry {
        let method: UInt16
        let compressedSize: Int
        let size: Int
        let offset: Int
    }

    static let maximumSize = 1 << 29

    let data: Data
    let entries: [String: Entry]

    init(_ data: Data) throws(ImportError) {
        self.data = Data(data)
        let bytes = self.data
        guard bytes.count >= 22 else {
            throw .unreadable
        }
        var end = bytes.count - 22
        let floor = max(0, bytes.count - 22 - 65_535)
        while end >= floor, Self.uint32(bytes, end) != 0x0605_4B50 {
            end -= 1
        }
        guard end >= floor else {
            throw .unreadable
        }
        let count = Int(Self.uint16(bytes, end + 10))
        var cursor = Int(Self.uint32(bytes, end + 16))
        var entries: [String: Entry] = [:]
        for _ in 0..<count {
            guard cursor + 46 <= bytes.count, Self.uint32(bytes, cursor) == 0x0201_4B50 else {
                throw .unreadable
            }
            let nameLength = Int(Self.uint16(bytes, cursor + 28))
            let extraLength = Int(Self.uint16(bytes, cursor + 30))
            let commentLength = Int(Self.uint16(bytes, cursor + 32))
            guard cursor + 46 + nameLength <= bytes.count else {
                throw .unreadable
            }
            let name = String(decoding: bytes[cursor + 46..<cursor + 46 + nameLength], as: UTF8.self)
            entries[name] = Entry(
                method: Self.uint16(bytes, cursor + 10),
                compressedSize: Int(Self.uint32(bytes, cursor + 20)),
                size: Int(Self.uint32(bytes, cursor + 24)),
                offset: Int(Self.uint32(bytes, cursor + 42))
            )
            cursor += 46 + nameLength + extraLength + commentLength
        }
        self.entries = entries
    }

    func contents(of name: String) throws(ImportError) -> Data? {
        guard let entry = entries[name] else {
            return nil
        }
        let header = entry.offset
        guard header + 30 <= data.count, Self.uint32(data, header) == 0x0403_4B50 else {
            throw .unreadable
        }
        let start = header + 30 + Int(Self.uint16(data, header + 26)) + Int(Self.uint16(data, header + 28))
        guard start + entry.compressedSize <= data.count else {
            throw .unreadable
        }
        let packed = data[start..<start + entry.compressedSize]
        switch entry.method {
        case 0:
            return Data(packed)
        case 8:
            return try Self.inflate(Data(packed), size: entry.size)
        default:
            throw .unreadable
        }
    }

    static func inflate(_ packed: Data, size: Int) throws(ImportError) -> Data {
        guard size > 0 else {
            return Data()
        }
        guard size <= maximumSize else {
            throw .unreadable
        }
        var output = Data(count: size)
        let written = output.withUnsafeMutableBytes { target in
            packed.withUnsafeBytes { source in
                compression_decode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, size,
                    source.bindMemory(to: UInt8.self).baseAddress!, packed.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        guard written == size else {
            throw .unreadable
        }
        return output
    }

    static func uint16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | UInt16(data[offset + 1]) << 8
    }

    static func uint32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(uint16(data, offset)) | UInt32(uint16(data, offset + 2)) << 16
    }
}

struct ZipWriter {
    struct Record {
        let name: Data
        let checksum: UInt32
        let method: UInt16
        let compressedSize: Int
        let size: Int
        let offset: Int
    }

    private(set) var body = Data()
    private(set) var records: [Record] = []

    mutating func add(_ name: String, _ content: Data) {
        let packed = Self.deflate(content)
        let isPacked = packed.map { $0.count < content.count } ?? false
        let stored = isPacked ? packed ?? content : content
        let record = Record(
            name: Data(name.utf8),
            checksum: Self.checksum(content),
            method: isPacked ? 8 : 0,
            compressedSize: stored.count,
            size: content.count,
            offset: body.count
        )
        body.append(uint32: 0x0403_4B50)
        body.append(uint16: 20)
        Self.append(record, to: &body)
        body.append(uint16: UInt16(record.name.count))
        body.append(uint16: 0)
        body.append(record.name)
        body.append(stored)
        records.append(record)
    }

    mutating func add(_ name: String, _ content: String) {
        add(name, Data(content.utf8))
    }

    func finish() -> Data {
        var directory = Data()
        for record in records {
            directory.append(uint32: 0x0201_4B50)
            directory.append(uint16: 20)
            directory.append(uint16: 20)
            Self.append(record, to: &directory)
            directory.append(uint16: UInt16(record.name.count))
            directory.append(Data(count: 12))
            directory.append(uint32: UInt32(record.offset))
            directory.append(record.name)
        }
        var data = body
        data.append(directory)
        data.append(uint32: 0x0605_4B50)
        data.append(uint32: 0)
        data.append(uint16: UInt16(records.count))
        data.append(uint16: UInt16(records.count))
        data.append(uint32: UInt32(directory.count))
        data.append(uint32: UInt32(body.count))
        data.append(uint16: 0)
        return data
    }

    static func append(_ record: Record, to data: inout Data) {
        data.append(uint16: 0x0800)
        data.append(uint16: record.method)
        data.append(uint16: 0)
        data.append(uint16: 0x5A21)
        data.append(uint32: record.checksum)
        data.append(uint32: UInt32(record.compressedSize))
        data.append(uint32: UInt32(record.size))
    }

    static func deflate(_ content: Data) -> Data? {
        guard !content.isEmpty else {
            return nil
        }
        let capacity = content.count + 1_024
        var output = Data(count: capacity)
        let written = output.withUnsafeMutableBytes { target in
            content.withUnsafeBytes { source in
                compression_encode_buffer(
                    target.bindMemory(to: UInt8.self).baseAddress!, capacity,
                    source.bindMemory(to: UInt8.self).baseAddress!, content.count,
                    nil, COMPRESSION_ZLIB
                )
            }
        }
        return written > 0 ? output.prefix(written) : nil
    }

    static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { value, _ in
            value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
        }
    }

    static func checksum(_ data: Data) -> UInt32 {
        ~data.reduce(~UInt32(0)) { ($0 >> 8) ^ table[Int(($0 ^ UInt32($1)) & 0xFF)] }
    }
}

extension Data {
    mutating func append(uint16 value: UInt16) {
        append(UInt8(truncatingIfNeeded: value))
        append(UInt8(truncatingIfNeeded: value >> 8))
    }

    mutating func append(uint32 value: UInt32) {
        append(uint16: UInt16(truncatingIfNeeded: value))
        append(uint16: UInt16(truncatingIfNeeded: value >> 16))
    }
}
