import CloudKit
import Foundation
import DocCore

public enum CloudStatus: Equatable, Sendable {
    case inactive
    case available
    case signedOut
    case unavailable
    case accountChanged
    case full
}

public enum AccountState: Equatable, Sendable {
    case available(String?)
    case signedOut
    case unavailable
}

public enum AccountEvent: Equatable, Sendable {
    case signIn(String)
    case signOut
    case switched(String)
}

public enum AccountChoice: Sendable {
    case merge
    case replace
}

public protocol CloudAccount: Sendable {
    func current() async -> AccountState
}

public protocol SyncEngineDriver: AnyObject, Sendable {
    func add(saves: [CKRecord.ID], deletes: [CKRecord.ID], zone: Bool)
    func removeSave(_ recordID: CKRecord.ID)
    func send() async throws
    func fetch() async throws
}

@MainActor
public protocol SyncHost: AnyObject, Sendable {
    var documentIDs: [DocumentID] { get }
    func snapshot(of id: DocumentID) -> TextDocument?
    func images(of ids: [DocumentID]) -> Set<ImageID>
    func imageData(for id: ImageID) -> Data?
    func absorb(_ documents: [TextDocument])
    func absorb(_ images: [ImageID: Data])
    func forget(_ ids: [DocumentID])
    func removeAllDocuments()
    func cloudStatusChanged(_ status: CloudStatus)
    func syncCompleted(at date: Date)
}

public actor CloudSync {
    public typealias EngineFactory = @Sendable (Data?, CloudSync) -> any SyncEngineDriver

    let host: any SyncHost
    let ledgerStore: LedgerStore
    let account: any CloudAccount
    let outgoing: URL
    let makeEngine: EngineFactory
    public private(set) var ledger: SyncLedger
    public private(set) var status: CloudStatus = .inactive
    var engine: (any SyncEngineDriver)?
    var candidate: String?
    var generation: Int
    var sent: [RecordKey: Int] = [:]
    var files: [CKRecord.ID: URL] = [:]

    public init(host: any SyncHost, ledger: LedgerStore, account: any CloudAccount, outgoing: URL, makeEngine: @escaping EngineFactory) {
        self.host = host
        ledgerStore = ledger
        self.account = account
        self.outgoing = outgoing
        self.makeEngine = makeEngine
        let loaded = ledger.load()
        self.ledger = loaded
        generation = loaded.pendingSaves.values.max() ?? 0
    }

    public static func standardOutgoing() -> URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return caches.appending(path: "Documents/Outgoing", directoryHint: .isDirectory)
    }

    public func start(deleted: [DocumentID] = []) async {
        try? FileManager.default.removeItem(at: outgoing)
        deleted.forEach { markDeleted(.document($0)) }
        persist()
        await refreshAccount()
    }

    public func refreshAccount() async {
        let wasRunning = engine != nil
        await updateAccount()
        if !wasRunning {
            await fetch()
        }
    }

    func updateAccount() async {
        switch await account.current() {
        case .signedOut:
            stopEngine()
            await publish(.signedOut)
        case .unavailable:
            stopEngine()
            await publish(.unavailable)
        case let .available(user):
            guard let user else {
                await startEngine()
                return
            }
            if let owner = ledger.owner, owner != user {
                await conflict(with: user)
            } else {
                await adopt(user)
            }
        }
    }

    func outsideCallbacks(_ work: @escaping @Sendable () async throws -> Void) async throws {
        try await Task.detached { try await work() }.value
    }

    public func fetch() async {
        guard let engine else {
            return
        }
        do {
            try await outsideCallbacks(engine.fetch)
            await host.syncCompleted(at: Date())
        } catch {}
    }

    public func synchronize() async {
        guard let engine else {
            return
        }
        do {
            try await outsideCallbacks(engine.send)
            try await outsideCallbacks(engine.fetch)
            await host.syncCompleted(at: Date())
        } catch {}
    }

    public func documentsChanged(_ ids: [DocumentID], sending: Bool = true) async {
        guard !ids.isEmpty else {
            return
        }
        let keys = await missingImages(of: ids) + ids.map(RecordKey.document)
        keys.forEach(mark)
        persist()
        guard let engine else {
            return
        }
        engine.add(saves: keys.map(CloudRecords.recordID), deletes: [], zone: !ledger.zoneReady)
        if sending {
            try? await outsideCallbacks(engine.send)
        }
    }

    public func documentsDeleted(_ ids: [DocumentID]) async {
        await delete(ids.map(RecordKey.document))
    }

    public func imagesDeleted(_ ids: [ImageID]) async {
        await delete(ids.map(RecordKey.image).filter { ledger.systemFields[$0] != nil || ledger.pendingSaves[$0] != nil })
    }

    func delete(_ keys: [RecordKey]) async {
        guard !keys.isEmpty else {
            return
        }
        keys.forEach(markDeleted)
        persist()
        guard let engine else {
            return
        }
        let recordIDs = keys.map(CloudRecords.recordID)
        recordIDs.forEach(engine.removeSave)
        engine.add(saves: [], deletes: recordIDs, zone: false)
        try? await outsideCallbacks(engine.send)
    }

    func missingImages(of ids: [DocumentID]) async -> [RecordKey] {
        await host.images(of: ids).map(RecordKey.image).filter { ledger.systemFields[$0] == nil && ledger.pendingSaves[$0] == nil }.sorted()
    }

    public func resolveAccountChange(_ choice: AccountChoice) async {
        guard let candidate else {
            return
        }
        if choice == .replace {
            await host.removeAllDocuments()
        }
        ledger = SyncLedger(owner: candidate)
        self.candidate = nil
        generation = 0
        persist()
        await startEngine()
        if choice == .merge {
            await uploadEverything()
        }
    }

    func adopt(_ user: String) async {
        let first = ledger.owner == nil
        ledger.owner = user
        persist()
        await startEngine()
        if first {
            await uploadEverything()
        }
    }

    func conflict(with user: String) async {
        stopEngine()
        ledger.engineState = nil
        persist()
        candidate = user
        await publish(.accountChanged)
    }

    func startEngine() async {
        candidate = nil
        guard engine == nil else {
            await publish(.available)
            return
        }
        let engine = makeEngine(ledger.engineState, self)
        self.engine = engine
        engine.add(
            saves: ledger.pendingSaves.keys.sorted().map(CloudRecords.recordID),
            deletes: ledger.pendingDeletes.sorted().map(CloudRecords.recordID),
            zone: !ledger.zoneReady
        )
        await publish(.available)
    }

    func stopEngine() {
        engine = nil
        sent = [:]
    }

    func uploadEverything() async {
        let ids = await host.documentIDs
        let keys = await missingImages(of: ids) + ids.map(RecordKey.document)
        keys.forEach(mark)
        persist()
        engine?.add(saves: keys.map(CloudRecords.recordID), deletes: [], zone: !ledger.zoneReady)
    }

    func mark(_ key: RecordKey) {
        generation += 1
        ledger.pendingSaves[key] = generation
        ledger.pendingDeletes.remove(key)
    }

    func markDeleted(_ key: RecordKey) {
        ledger.pendingSaves[key] = nil
        ledger.pendingDeletes.insert(key)
    }

    func publish(_ status: CloudStatus) async {
        guard status != self.status else {
            return
        }
        self.status = status
        await host.cloudStatusChanged(status)
    }

    func persist() {
        try? ledgerStore.save(ledger)
    }

    func engineReported(_ event: AccountEvent) async {
        switch event {
        case let .signIn(user):
            if let owner = ledger.owner, owner != user {
                await conflict(with: user)
            } else {
                await adopt(user)
            }
        case .signOut:
            stopEngine()
            ledger.engineState = nil
            persist()
            await publish(.signedOut)
        case let .switched(user):
            stopEngine()
            ledger.engineState = nil
            persist()
            if ledger.owner == user {
                await startEngine()
            } else {
                await conflict(with: user)
            }
        }
    }

    func stateChanged(_ state: Data?) {
        ledger.engineState = state
        persist()
    }

    func zoneSaved() {
        ledger.zoneReady = true
        persist()
    }

    func zoneDeleted(encryptionReset: Bool) async {
        ledger.zoneReady = false
        ledger.systemFields = [:]
        persist()
        if encryptionReset {
            await uploadEverything()
        }
    }

    func record(for recordID: CKRecord.ID) async -> CKRecord? {
        guard let key = CloudRecords.key(of: recordID), let content = await content(of: key) else {
            engine?.removeSave(recordID)
            if let key = CloudRecords.key(of: recordID) {
                ledger.pendingSaves[key] = nil
                persist()
            }
            return nil
        }
        let url = outgoing.appending(path: UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: outgoing, withIntermediateDirectories: true)
            try content.data().write(to: url, options: .atomic)
        } catch {
            return nil
        }
        discardFile(of: recordID)
        files[recordID] = url
        sent[key] = ledger.pendingSaves[key] ?? 0
        switch content {
        case let .document(document):
            return CloudRecords.record(for: document, content: url, systemFields: ledger.systemFields[key])
        case let .image(id, _):
            return CloudRecords.record(for: id, content: url)
        }
    }

    enum Content {
        case document(TextDocument)
        case image(ImageID, Data)

        func data() throws -> Data {
            switch self {
            case let .document(document): try DocumentArchive.encode(document)
            case let .image(_, data): data
            }
        }
    }

    func content(of key: RecordKey) async -> Content? {
        switch key {
        case let .document(id): await host.snapshot(of: id).map(Content.document)
        case let .image(id): await host.imageData(for: id).map { .image(id, $0) }
        }
    }

    func discardFile(of recordID: CKRecord.ID) {
        if let url = files.removeValue(forKey: recordID) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    func sent(saved: [CKRecord], failed: [(record: CKRecord, error: CKError)], deleted: [CKRecord.ID], failedDeletes: [CKRecord.ID: CKError]) async {
        var requeue: [CKRecord.ID] = []
        var absorbed: [TextDocument] = []
        var needsZone = false
        var needsFetch = false
        var full = false
        for record in saved {
            discardFile(of: record.recordID)
            guard let key = CloudRecords.key(of: record.recordID) else {
                continue
            }
            ledger.systemFields[key] = CloudRecords.systemFields(of: record)
            let generation = sent.removeValue(forKey: key)
            if let generation, ledger.pendingSaves[key] == generation {
                ledger.pendingSaves[key] = nil
            } else if ledger.pendingSaves[key] != nil {
                requeue.append(record.recordID)
            }
        }
        for failure in failed {
            let recordID = failure.record.recordID
            discardFile(of: recordID)
            guard let key = CloudRecords.key(of: recordID) else {
                continue
            }
            sent[key] = nil
            switch failure.error.code {
            case .serverRecordChanged:
                if key.image != nil {
                    ledger.systemFields[key] = CloudRecords.systemFields(of: failure.error.serverRecord ?? failure.record)
                    ledger.pendingSaves[key] = nil
                } else if let server = failure.error.serverRecord, let document = try? CloudRecords.document(from: server) {
                    ledger.systemFields[key] = CloudRecords.systemFields(of: server)
                    absorbed.append(document)
                    requeue.append(recordID)
                } else {
                    needsFetch = true
                }
            case .zoneNotFound:
                ledger.zoneReady = false
                needsZone = true
                requeue.append(recordID)
            case .unknownItem:
                ledger.systemFields[key] = nil
                requeue.append(recordID)
            case .quotaExceeded:
                full = true
            default:
                break
            }
        }
        let removed = deleted + failedDeletes.filter { $0.value.code == .unknownItem || $0.value.code == .zoneNotFound }.map(\.key)
        for recordID in removed {
            guard let key = CloudRecords.key(of: recordID) else {
                continue
            }
            ledger.pendingDeletes.remove(key)
            ledger.systemFields[key] = nil
        }
        persist()
        if !saved.isEmpty || !removed.isEmpty {
            await host.syncCompleted(at: Date())
        }
        if !absorbed.isEmpty {
            await host.absorb(absorbed)
        }
        if !requeue.isEmpty || needsZone {
            engine?.add(saves: requeue, deletes: [], zone: needsZone)
        }
        if needsFetch {
            Task { await fetch() }
        }
        if full {
            await publish(.full)
        } else if status == .full, !saved.isEmpty {
            await publish(.available)
        }
    }

    func received(_ records: [CKRecord], deletions: [CKRecord.ID]) async {
        var documents: [TextDocument] = []
        var images: [ImageID: Data] = [:]
        var requeue: [CKRecord.ID] = []
        for record in records {
            guard let key = CloudRecords.key(of: record.recordID) else {
                continue
            }
            switch key {
            case .document:
                guard let document = try? CloudRecords.document(from: record) else {
                    continue
                }
                documents.append(document)
                if ledger.pendingSaves[key] != nil {
                    requeue.append(record.recordID)
                }
            case let .image(id):
                guard let data = try? CloudRecords.image(from: record) else {
                    continue
                }
                images[id] = data
            }
            ledger.systemFields[key] = CloudRecords.systemFields(of: record)
        }
        var forgotten: [DocumentID] = []
        var lostImages: Set<ImageID> = []
        for recordID in deletions {
            guard let key = CloudRecords.key(of: recordID) else {
                continue
            }
            ledger.systemFields[key] = nil
            if ledger.pendingSaves[key] != nil {
                requeue.append(recordID)
                continue
            }
            switch key {
            case let .document(id): forgotten.append(id)
            case let .image(id): lostImages.insert(id)
            }
        }
        persist()
        await host.syncCompleted(at: Date())
        if !images.isEmpty {
            await host.absorb(images)
        }
        if !documents.isEmpty {
            await host.absorb(documents)
        }
        if !forgotten.isEmpty {
            await host.forget(forgotten)
        }
        if !lostImages.isEmpty {
            let used = await host.images(of: host.documentIDs).intersection(lostImages).map(RecordKey.image).sorted()
            used.forEach(mark)
            persist()
            requeue += used.map(CloudRecords.recordID)
        }
        if !requeue.isEmpty {
            engine?.add(saves: requeue, deletes: [], zone: false)
        }
    }
}
