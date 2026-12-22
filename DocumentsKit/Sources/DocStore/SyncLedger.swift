import Foundation
import DocCore

public struct SyncLedger: Codable, Equatable, Sendable {
    public var owner: String?
    public var engineState: Data?
    public var systemFields: [RecordKey: Data] = [:]
    public var pendingSaves: [RecordKey: Int] = [:]
    public var pendingDeletes: Set<RecordKey> = []
    public var zoneReady = false

    public init(owner: String? = nil) {
        self.owner = owner
    }
}

public struct LedgerStore: Sendable {
    public let url: URL

    public init(url: URL) {
        self.url = url
    }

    public static func standard() -> LedgerStore {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return LedgerStore(url: support.appending(path: "Documents/Sync/ledger.plist"))
    }

    public func load() -> SyncLedger {
        guard let data = try? Data(contentsOf: url), let ledger = try? PropertyListDecoder().decode(SyncLedger.self, from: data) else {
            return SyncLedger()
        }
        return ledger
    }

    public func save(_ ledger: SyncLedger) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try encoder.encode(ledger).write(to: url, options: .atomic)
    }
}
