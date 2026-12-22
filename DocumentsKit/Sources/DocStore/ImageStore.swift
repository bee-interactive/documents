import DocCore
import Foundation

public struct ImageStore: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    public static func standard() -> ImageStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ImageStore(directory: support.appending(path: "Documents/Images", directoryHint: .isDirectory))
    }

    public func url(for id: ImageID) -> URL {
        directory.appending(path: id.uuid.uuidString)
    }

    public func contains(_ id: ImageID) -> Bool {
        FileManager.default.fileExists(atPath: url(for: id).path)
    }

    public func data(for id: ImageID) -> Data? {
        try? Data(contentsOf: url(for: id))
    }

    public func save(_ data: Data, as id: ImageID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: url(for: id), options: .atomic)
    }

    public func remove(_ id: ImageID) {
        try? FileManager.default.removeItem(at: url(for: id))
    }

    public func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    public static let grace: TimeInterval = 24 * 60 * 60

    public func candidates(besides used: Set<ImageID>, now: Date = Date(), grace: TimeInterval = grace) -> [ImageID] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        return files.compactMap { url -> ImageID? in
            guard let id = UUID(uuidString: url.lastPathComponent).map(ImageID.init), !used.contains(id) else {
                return nil
            }
            let saved = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? now
            return now.timeIntervalSince(saved) >= grace ? id : nil
        }.sorted()
    }
}
