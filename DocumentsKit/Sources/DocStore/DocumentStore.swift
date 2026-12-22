import Foundation
import DocCore

public struct DocumentStore: Sendable {
    public static let fileExtension = "document"

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static func standard() -> DocumentStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return DocumentStore(directory: support.appending(path: "Documents/Documents", directoryHint: .isDirectory))
    }

    public func url(for id: DocumentID) -> URL {
        directory.appending(path: "\(id.uuid.uuidString).\(Self.fileExtension)")
    }

    public func loadAll() -> [TextDocument] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == Self.fileExtension }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else {
                    return nil
                }
                return try? DocumentArchive.decode(data)
            }
    }

    public func save(_ document: TextDocument) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try DocumentArchive.encode(document).write(to: url(for: document.id), options: .atomic)
    }

    public func remove(_ id: DocumentID) throws {
        let file = url(for: id)
        guard FileManager.default.fileExists(atPath: file.path) else {
            return
        }
        try FileManager.default.removeItem(at: file)
    }
}

public enum TrashPolicy {
    public static let retention: TimeInterval = 30 * 24 * 60 * 60

    public static func isExpired(_ document: TextDocument, now: Date = Date(), after retention: TimeInterval? = retention) -> Bool {
        guard let retention, let trashed = document.trashed.value else {
            return false
        }
        return now.timeIntervalSince(trashed) >= retention
    }
}

public actor DocumentWriter {
    let store: DocumentStore
    var written: [DocumentID: Int] = [:]

    public init(store: DocumentStore) {
        self.store = store
    }

    public func save(_ document: TextDocument, generation: Int) throws {
        guard generation > written[document.id, default: -1] else {
            return
        }
        try store.save(document)
        written[document.id] = generation
    }

    public func remove(_ id: DocumentID, generation: Int) throws {
        guard generation > written[id, default: -1] else {
            return
        }
        written[id] = generation
        try store.remove(id)
    }
}
