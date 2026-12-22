import DocCore
import Foundation

public struct HistoryVersion: Identifiable, Hashable, Sendable {
    public enum Reason: String, Codable, Sendable {
        case writing
        case conflict
        case restoration
        case assistant
    }

    public let url: URL
    public let date: Date
    public let reason: Reason
    public let images: Set<ImageID>

    public var id: URL {
        url
    }
}

public struct HistoryStore: Sendable {
    static let magic = Data("DCHV".utf8)
    static let fileExtension = "version"
    public static let limit = 50
    public static let interval: TimeInterval = 10 * 60

    struct Header: Codable {
        let date: Date
        let reason: HistoryVersion.Reason
        let images: Set<ImageID>
    }

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static func standard() -> HistoryStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return HistoryStore(directory: support.appending(path: "Documents/History", directoryHint: .isDirectory))
    }

    func folder(for id: DocumentID) -> URL {
        directory.appending(path: id.uuid.uuidString, directoryHint: .isDirectory)
    }

    public func versions(of id: DocumentID) -> [HistoryVersion] {
        versions(in: folder(for: id))
    }

    func versions(in folder: URL) -> [HistoryVersion] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == Self.fileExtension }
            .compactMap { url in
                Self.header(of: url).map { HistoryVersion(url: url.standardizedFileURL, date: $0.date, reason: $0.reason, images: $0.images) }
            }
            .sorted { $0.date != $1.date ? $0.date > $1.date : $0.url.path > $1.url.path }
    }

    static func header(of url: URL) -> Header? {
        guard let file = try? FileHandle(forReadingFrom: url) else {
            return nil
        }
        defer { try? file.close() }
        guard let head = try? file.read(upToCount: magic.count + 4), head.count == magic.count + 4, head.prefix(magic.count) == magic else {
            return nil
        }
        let length = head.suffix(4).reduce(0) { $0 << 8 | Int($1) }
        guard let body = try? file.read(upToCount: length), body.count == length else {
            return nil
        }
        return try? JSONDecoder().decode(Header.self, from: body)
    }

    public func document(for version: HistoryVersion) -> TextDocument? {
        guard let data = try? Data(contentsOf: version.url), data.count > Self.magic.count + 4 else {
            return nil
        }
        let length = data[Self.magic.count..<Self.magic.count + 4].reduce(0) { $0 << 8 | Int($1) }
        return try? DocumentArchive.decode(Data(data.dropFirst(Self.magic.count + 4 + length)))
    }

    @discardableResult
    public func add(_ document: TextDocument, reason: HistoryVersion.Reason, date: Date = Date()) throws -> Bool {
        let existing = versions(of: document.id)
        if let latest = existing.first, let previous = self.document(for: latest), previous.contents == document.contents {
            return false
        }
        let header = try JSONEncoder().encode(Header(date: date, reason: reason, images: document.images))
        let length = UInt32(header.count)
        let prefix = Self.magic + Data([24, 16, 8, 0].map { UInt8(truncatingIfNeeded: length >> $0) })
        let folder = folder(for: document.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = "\(Int(date.timeIntervalSince1970 * 1_000))-\(UUID().uuidString).\(Self.fileExtension)"
        try (prefix + header + DocumentArchive.encode(document)).write(to: folder.appending(path: name), options: .atomic)
        for version in versions(of: document.id).dropFirst(Self.limit) {
            try? FileManager.default.removeItem(at: version.url)
        }
        return true
    }

    public func remove(_ id: DocumentID) {
        try? FileManager.default.removeItem(at: folder(for: id))
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    public var images: Set<ImageID> {
        let folders = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return folders.reduce(into: []) { result, folder in
            versions(in: folder).forEach { result.formUnion($0.images) }
        }
    }
}
