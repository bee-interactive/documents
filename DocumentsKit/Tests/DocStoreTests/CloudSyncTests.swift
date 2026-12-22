import CloudKit
import DocCore
@testable import DocStore
import Foundation
import Testing

@MainActor
final class CloudSyncTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "documents-sync-\(UUID().uuidString)")
    let log = EngineLog()
    let first = note("Courses", ["Pain"])
    let second = note("Vacances", ["Lisbonne"])
    var host = FakeHost([])
    var account = FakeAccount(.available("alice"))

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    var ledgerStore: LedgerStore {
        LedgerStore(url: root.appending(path: "ledger.plist"))
    }

    var engine: FakeEngine? {
        log.engines.last
    }

    func make(_ documents: [TextDocument]? = nil, account state: AccountState = .available("alice"), ledger: SyncLedger? = nil) throws -> CloudSync {
        if let ledger {
            try ledgerStore.save(ledger)
        }
        host = FakeHost(documents ?? [first, second])
        account = FakeAccount(state)
        let log = log
        return CloudSync(host: host, ledger: ledgerStore, account: account, outgoing: root.appending(path: "Outgoing")) { state, _ in
            let engine = FakeEngine(state: state)
            log.engines.append(engine)
            return engine
        }
    }

    @Test func aFirstAccountAdoptsLocalDocuments() async throws {
        let sync = try make()
        await sync.start()
        let engine = try #require(engine)
        #expect(Set(engine.saves) == [recordID(first), recordID(second)])
        #expect(engine.zones > 0)
        #expect(await sync.ledger.owner == "alice")
        #expect(ledgerStore.load().owner == "alice")
        #expect(host.statuses == [.available])
    }

    @Test func theSameAccountResumesPendingWork() async throws {
        var ledger = SyncLedger(owner: "alice")
        let gone = DocumentID()
        ledger.pendingSaves[key(first)] = 3
        ledger.pendingDeletes = [.document(gone)]
        ledger.zoneReady = true
        ledger.engineState = Data("state".utf8)
        let sync = try make(ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        #expect(engine.state == Data("state".utf8))
        #expect(engine.saves == [recordID(first)])
        #expect(engine.deletes == [CloudRecords.recordID(for: .document(gone))])
        #expect(engine.zones == 0)
        await sync.documentsChanged([second.id])
        #expect(engine.saves == [recordID(first), recordID(second)])
        #expect(engine.sends == 1)
        #expect(await sync.ledger.pendingSaves[key(second)] == 4)
        await sync.documentsChanged([])
        await sync.documentsChanged([first.id], sending: false)
        #expect(engine.sends == 1)
        await sync.fetch()
        #expect(engine.fetches == 2)
    }

    @Test func anotherAccountWaitsForAChoiceThenMerges() async throws {
        var ledger = SyncLedger(owner: "alice")
        ledger.systemFields[key(first)] = Data("fields".utf8)
        ledger.engineState = Data("state".utf8)
        let sync = try make(account: .available("bob"), ledger: ledger)
        await sync.start()
        #expect(log.engines.isEmpty)
        #expect(host.statuses == [.accountChanged])
        #expect(host.documents.count == 2)
        #expect(await sync.ledger.engineState == nil)
        await sync.documentsChanged([first.id])
        #expect(log.engines.isEmpty)
        await sync.resolveAccountChange(.merge)
        let engine = try #require(engine)
        #expect(engine.state == nil)
        #expect(Set(engine.saves) == [recordID(first), recordID(second)])
        #expect(await sync.ledger.owner == "bob")
        #expect(await sync.ledger.systemFields.isEmpty)
        #expect(host.statuses == [.accountChanged, .available])
        #expect(!host.cleared)
    }

    @Test func replacingClearsThisMacFirst() async throws {
        let sync = try make(account: .available("bob"), ledger: SyncLedger(owner: "alice"))
        await sync.resolveAccountChange(.replace)
        #expect(log.engines.isEmpty)
        await sync.start()
        await sync.resolveAccountChange(.replace)
        let engine = try #require(engine)
        #expect(host.cleared)
        #expect(engine.saves.isEmpty)
        #expect(await sync.ledger == {
            var expected = SyncLedger(owner: "bob")
            expected.pendingSaves = [:]
            return expected
        }())
    }

    @Test func returningToTheOwnerResolvesTheConflict() async throws {
        let sync = try make(account: .available("bob"), ledger: SyncLedger(owner: "alice"))
        await sync.start()
        account.state = .available("alice")
        await sync.refreshAccount()
        #expect(engine != nil)
        #expect(host.statuses == [.accountChanged, .available])
        await sync.resolveAccountChange(.replace)
        #expect(!host.cleared)
    }

    @Test func signedOutAndUnavailableKeepLocalWork() async throws {
        let sync = try make(account: .signedOut)
        await sync.start()
        #expect(log.engines.isEmpty)
        await sync.documentsChanged([first.id])
        #expect(await sync.ledger.pendingSaves[key(first)] != nil)
        account.state = .available("alice")
        await sync.refreshAccount()
        let engine = try #require(engine)
        #expect(engine.saves.filter { $0 == recordID(first) }.count == 2)
        await sync.refreshAccount()
        #expect(log.engines.count == 1)
        account.state = .unavailable
        await sync.refreshAccount()
        #expect(await sync.engine == nil)
        #expect(host.statuses == [.signedOut, .available, .unavailable])
        #expect(host.documents.count == 2)
    }

    @Test func anUnknownIdentityWaitsForTheEngine() async throws {
        let sync = try make(account: .available(nil))
        await sync.start()
        let engine = try #require(engine)
        #expect(engine.saves.isEmpty)
        #expect(await sync.ledger.owner == nil)
        await sync.engineReported(.signIn("alice"))
        #expect(await sync.ledger.owner == "alice")
        #expect(Set(engine.saves) == [recordID(first), recordID(second)])
        #expect(log.engines.count == 1)
        await sync.engineReported(.switched("bob"))
        #expect(await sync.engine == nil)
        #expect(host.statuses.last == .accountChanged)
    }

    @Test func engineAccountEvents() async throws {
        var ledger = SyncLedger(owner: "alice")
        ledger.engineState = Data("state".utf8)
        let sync = try make(ledger: ledger)
        await sync.start()
        await sync.engineReported(.signOut)
        #expect(await sync.engine == nil)
        #expect(await sync.ledger.engineState == nil)
        #expect(host.statuses == [.available, .signedOut])
        await sync.engineReported(.switched("alice"))
        #expect(log.engines.count == 2)
        #expect(host.statuses.last == .available)
        await sync.engineReported(.signIn("carol"))
        #expect(await sync.engine == nil)
        #expect(host.statuses.last == .accountChanged)
        #expect(host.documents.count == 2)
    }

    @Test func recordsCarryTheLatestSnapshot() async throws {
        let sync = try make()
        await sync.start()
        let record = try #require(await sync.record(for: recordID(first)))
        #expect(try CloudRecords.document(from: record) == first)
        let file = try #require((record[CloudRecords.Field.content] as? CKAsset)?.fileURL)
        _ = await sync.record(for: recordID(first))
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let missing = CloudRecords.recordID(for: .document(DocumentID()))
        #expect(await sync.record(for: missing) == nil)
        #expect(engine?.removed == [missing])
        #expect(await sync.record(for: CKRecord.ID(recordName: "x")) == nil)
    }

    @Test func savesClearPendingWorkOnlyWhenCurrent() async throws {
        let sync = try make()
        await sync.start()
        let engine = try #require(engine)
        let early = try #require(await sync.record(for: recordID(first)))
        await sync.documentsChanged([first.id], sending: false)
        await sync.sent(saved: [early], failed: [], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.pendingSaves[key(first)] != nil)
        #expect(await sync.ledger.systemFields[key(first)] != nil)
        #expect(engine.saves.filter { $0 == recordID(first) }.count == 3)
        let late = try #require(await sync.record(for: recordID(first)))
        let file = try #require((late[CloudRecords.Field.content] as? CKAsset)?.fileURL)
        await sync.sent(saved: [late, CKRecord(recordType: "Document", recordID: CKRecord.ID(recordName: "x"))], failed: [], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.pendingSaves[key(first)] == nil)
        #expect(!FileManager.default.fileExists(atPath: file.path))
        let stale = CKRecord(recordType: "Document", recordID: recordID(first))
        await sync.sent(saved: [stale], failed: [], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.pendingSaves[key(first)] == nil)
    }

    @Test func conflictsMergeTheServerVersion() async throws {
        let base = note("Partagé", ["un", "deux"])
        let here = DocumentEngine(document: base, clock: HybridLogicalClock(node: UUID(), physicalTime: { 2_000 }))
        here.insert(" ici", at: DocumentPosition(block: 0, offset: 2))
        let there = DocumentEngine(document: base, clock: HybridLogicalClock(node: UUID(), physicalTime: { 3_000 }))
        there.insert(" là", at: DocumentPosition(block: 1, offset: 4))
        let local = here.document
        let remote = there.document
        let sync = try make([local])
        await sync.start()
        let engine = try #require(engine)
        let mine = try #require(await sync.record(for: recordID(local)))
        let server = try serverRecord(for: remote, in: root.appending(path: "Server"))
        let error = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: server])
        await sync.sent(saved: [], failed: [(mine, error)], deleted: [], failedDeletes: [:])
        let merged = try #require(host.documents[local.id])
        #expect(merged.contents.map(\.displayText) == ["un ici", "deux là"])
        #expect(engine.saves.last == mine.recordID)
        #expect(await sync.ledger.systemFields[key(local)] == CloudRecords.systemFields(of: server))
        let bare = CKError(.serverRecordChanged)
        let fetches = engine.fetches
        await sync.sent(saved: [], failed: [(mine, bare)], deleted: [], failedDeletes: [:])
        #expect(host.absorbed.count == 1)
        #expect(await sync.ledger.pendingSaves[key(local)] != nil)
        while engine.fetches == fetches {
            await Task.yield()
        }
    }

    @Test func launchingFetchesWhatChangedElsewhere() async throws {
        let sync = try make(ledger: SyncLedger(owner: "alice"))
        await sync.fetch()
        #expect(engine == nil)
        await sync.start()
        let engine = try #require(engine)
        #expect(engine.fetches == 1)
        await sync.refreshAccount()
        #expect(engine.fetches == 1)
        account.state = .signedOut
        await sync.refreshAccount()
        account.state = .available("alice")
        await sync.refreshAccount()
        #expect(log.engines.count == 2)
        #expect(log.engines.map(\.fetches) == [1, 1])
    }

    @Test func aConflictWithoutContentFetchesOutsideTheCallback() async throws {
        let base = note("Partagé", ["un", "deux"])
        let here = DocumentEngine(document: base, clock: HybridLogicalClock(node: UUID(), physicalTime: { 2_000 }))
        here.insert(" ici", at: DocumentPosition(block: 0, offset: 2))
        let there = DocumentEngine(document: base, clock: HybridLogicalClock(node: UUID(), physicalTime: { 3_000 }))
        there.insert(" là", at: DocumentPosition(block: 1, offset: 4))
        let local = here.document
        let sync = try make([local])
        await sync.start()
        let engine = try #require(engine)
        let mine = try #require(await sync.record(for: recordID(local)))
        let bare = CKRecord(recordType: "Document", recordID: recordID(local))
        let saves = engine.saves.count
        let fetches = engine.fetches
        await Callback.$isRunning.withValue(true) {
            await sync.sent(saved: [], failed: [(mine, CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: bare]))], deleted: [], failedDeletes: [:])
        }
        #expect(engine.saves.count == saves)
        #expect(await sync.ledger.pendingSaves[key(local)] != nil)
        for _ in 0..<400 where engine.fetches == fetches {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(engine.fetches == fetches + 1)
        #expect(engine.misuses == 0)
        let server = try serverRecord(for: there.document, in: root.appending(path: "Server"))
        await Callback.$isRunning.withValue(true) {
            await sync.received([server], deletions: [])
        }
        #expect(host.documents[local.id]?.contents.map(\.displayText) == ["un ici", "deux là"])
        #expect(engine.saves.count == saves + 1)
        #expect(engine.saves.last == recordID(local))
        #expect(await sync.ledger.systemFields[key(local)] == CloudRecords.systemFields(of: server))
    }

    @Test func workStartedByACallbackLeavesIt() async throws {
        let sync = try make()
        await sync.start()
        let engine = try #require(engine)
        await Callback.$isRunning.withValue(true) {
            await sync.fetch()
            await sync.synchronize()
            await sync.documentsChanged([first.id])
            await sync.documentsDeleted([second.id])
        }
        #expect(engine.fetches == 3)
        #expect(engine.sends == 3)
        #expect(engine.misuses == 0)
    }

    @Test func failuresRetryWhereItMakesSense() async throws {
        var ledger = SyncLedger(owner: "alice")
        ledger.zoneReady = true
        ledger.systemFields[key(first)] = Data("fields".utf8)
        let sync = try make(ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        let record = try #require(await sync.record(for: recordID(first)))
        await sync.sent(saved: [], failed: [(record, CKError(.zoneNotFound))], deleted: [], failedDeletes: [:])
        #expect(engine.zones == 1)
        #expect(await sync.ledger.zoneReady == false)
        #expect(engine.saves.last == record.recordID)
        await sync.sent(saved: [], failed: [(record, CKError(.unknownItem))], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.systemFields[key(first)] == nil)
        let count = engine.saves.count
        await sync.sent(saved: [], failed: [(record, CKError(.networkFailure))], deleted: [], failedDeletes: [:])
        #expect(engine.saves.count == count)
        await sync.sent(saved: [], failed: [(record, CKError(.quotaExceeded))], deleted: [], failedDeletes: [:])
        #expect(host.statuses.last == .full)
        await sync.sent(saved: [], failed: [(CKRecord(recordType: "Document"), CKError(.quotaExceeded))], deleted: [], failedDeletes: [:])
        await sync.sent(saved: [], failed: [], deleted: [], failedDeletes: [:])
        #expect(host.statuses.last == .full)
        await sync.sent(saved: [record], failed: [], deleted: [], failedDeletes: [:])
        #expect(host.statuses.last == .available)
    }

    @Test func remoteChangesReachTheHost() async throws {
        var ledger = SyncLedger(owner: "alice")
        ledger.pendingSaves[key(second)] = 1
        let sync = try make(ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        let arrival = note("Nouveau", ["Bonjour"])
        let record = try serverRecord(for: arrival, in: root.appending(path: "Server"))
        let broken = CKRecord(recordType: "Document", recordID: CloudRecords.recordID(for: .document(DocumentID())))
        let other = CKRecord(recordType: "Note", recordID: CloudRecords.recordID(for: .document(DocumentID())))
        let foreign = CKRecord(recordType: "Document", recordID: CKRecord.ID(recordName: "x"))
        await sync.received([record, broken, other, foreign], deletions: [recordID(first), recordID(second), CKRecord.ID(recordName: "y")])
        #expect(host.absorbed == [arrival])
        #expect(host.forgotten == [first.id])
        #expect(host.documents[second.id] != nil)
        #expect(engine.saves.last == recordID(second))
        #expect(await sync.ledger.systemFields[key(arrival)] != nil)
        #expect(await sync.ledger.systemFields.count == 1)
        await sync.received([], deletions: [])
        #expect(host.absorbed.count == 1)
    }

    @Test func deletionsAreSentAndCleared() async throws {
        let purged = DocumentID()
        let sync = try make()
        await sync.start(deleted: [purged])
        let engine = try #require(engine)
        #expect(engine.deletes == [CloudRecords.recordID(for: .document(purged))])
        await sync.documentsDeleted([])
        await sync.documentsDeleted([first.id])
        #expect(engine.removed == [recordID(first)])
        #expect(engine.deletes.last == recordID(first))
        #expect(engine.sends == 1)
        #expect(await sync.ledger.pendingSaves[key(first)] == nil)
        await sync.documentsChanged([first.id], sending: false)
        #expect(await sync.ledger.pendingDeletes == [.document(purged)])
        await sync.documentsDeleted([first.id, second.id])
        await sync.sent(saved: [], failed: [], deleted: [recordID(first), CKRecord.ID(recordName: "z")], failedDeletes: [
            recordID(second): CKError(.unknownItem),
            CloudRecords.recordID(for: .document(purged)): CKError(.networkFailure),
        ])
        #expect(await sync.ledger.pendingDeletes == [.document(purged)])
        let offline = try make(account: .signedOut)
        await offline.start()
        await offline.documentsDeleted([first.id])
        #expect(await offline.ledger.pendingDeletes.contains(key(first)))
    }

    @Test func successfulExchangesAreReportedToTheHost() async throws {
        let idle = try make(account: .signedOut)
        await idle.start()
        await idle.fetch()
        await idle.synchronize()
        #expect(host.syncs.isEmpty)
        let sync = try make()
        await sync.start()
        let engine = try #require(engine)
        #expect(host.syncs.count == 1)
        await sync.synchronize()
        #expect(engine.sends == 1)
        #expect(engine.fetches == 2)
        #expect(host.syncs.count == 2)
        await sync.fetch()
        #expect(engine.fetches == 3)
        #expect(host.syncs.count == 3)
        engine.failure = CKError(.networkUnavailable)
        await sync.synchronize()
        await sync.fetch()
        #expect(engine.sends == 2)
        #expect(engine.fetches == 4)
        #expect(host.syncs.count == 3)
        await sync.sent(saved: [], failed: [], deleted: [], failedDeletes: [:])
        #expect(host.syncs.count == 3)
        await sync.sent(saved: [], failed: [], deleted: [recordID(first)], failedDeletes: [:])
        #expect(host.syncs.count == 4)
        await sync.received([], deletions: [])
        #expect(host.syncs.count == 5)
    }

    @Test func zoneAndStateEvents() async throws {
        var ledger = SyncLedger(owner: "alice")
        ledger.systemFields[key(first)] = Data("fields".utf8)
        let sync = try make(ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        await sync.zoneSaved()
        #expect(ledgerStore.load().zoneReady)
        let zones = engine.zones
        await sync.documentsChanged([first.id], sending: false)
        #expect(engine.zones == zones)
        await sync.stateChanged(Data("next".utf8))
        #expect(ledgerStore.load().engineState == Data("next".utf8))
        await sync.zoneDeleted(encryptionReset: false)
        #expect(await sync.ledger.systemFields.isEmpty)
        #expect(await sync.ledger.zoneReady == false)
        let saves = engine.saves.count
        await sync.zoneDeleted(encryptionReset: true)
        #expect(engine.saves.count == saves + 2)
    }

    @Test func imagesTravelBeforeTheDocumentsThatUseThem() async throws {
        let image = ImageID()
        let trip = note("Voyage", ["Photo"], image: image)
        let sync = try make([trip])
        host.pictures[image] = Data([1, 2, 3])
        await sync.start()
        let engine = try #require(engine)
        #expect(engine.saves == [recordID(image), recordID(trip)])
        let record = try #require(await sync.record(for: recordID(image)))
        #expect(try CloudRecords.image(from: record) == Data([1, 2, 3]))
        await sync.sent(saved: [record], failed: [], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.pendingSaves[.image(image)] == nil)
        await sync.documentsChanged([trip.id], sending: false)
        #expect(engine.saves.filter { $0 == recordID(image) }.count == 1)
        #expect(await sync.record(for: recordID(ImageID())) == nil)
    }

    @Test func anImageAlreadyOnTheServerIsDone() async throws {
        let image = ImageID()
        let sync = try make([note("Voyage", image: image)])
        host.pictures[image] = Data([1])
        await sync.start()
        let engine = try #require(engine)
        let record = try #require(await sync.record(for: recordID(image)))
        let count = engine.saves.count
        await sync.sent(saved: [], failed: [(record, CKError(.serverRecordChanged))], deleted: [], failedDeletes: [:])
        #expect(await sync.ledger.pendingSaves[.image(image)] == nil)
        #expect(await sync.ledger.systemFields[.image(image)] != nil)
        #expect(engine.saves.count == count)
    }

    @Test func receivedImagesReachTheHost() async throws {
        let image = ImageID()
        let sync = try make()
        await sync.start()
        let record = try serverRecord(for: image, Data([7]), in: root.appending(path: "Server"))
        let broken = CKRecord(recordType: "Image", recordID: recordID(ImageID()))
        await sync.received([record, broken], deletions: [])
        #expect(host.pictures == [image: Data([7])])
        #expect(await sync.ledger.systemFields.count == 1)
    }

    @Test func anImageDeletedElsewhereButStillUsedComesBack() async throws {
        let used = ImageID()
        let unused = ImageID()
        var ledger = SyncLedger(owner: "alice")
        ledger.systemFields[.image(used)] = Data([1])
        ledger.systemFields[.image(unused)] = Data([1])
        let sync = try make([note("Voyage", image: used)], ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        await sync.received([], deletions: [recordID(used), recordID(unused)])
        #expect(engine.saves == [recordID(used)])
        #expect(await sync.ledger.pendingSaves[.image(used)] != nil)
        #expect(await sync.ledger.systemFields.isEmpty)
    }

    @Test func onlyKnownImagesAreDeletedFromTheServer() async throws {
        let known = ImageID()
        var ledger = SyncLedger(owner: "alice")
        ledger.systemFields[.image(known)] = Data([1])
        let sync = try make([first], ledger: ledger)
        await sync.start()
        let engine = try #require(engine)
        await sync.imagesDeleted([known, ImageID()])
        #expect(engine.deletes == [recordID(known)])
    }

    @Test func aNewerFormatIsNeverOverwritten() async throws {
        let sync = try make([first])
        await sync.start()
        let engine = try #require(engine)
        let mine = try #require(await sync.record(for: recordID(first)))
        let server = CKRecord(recordType: "Document", recordID: recordID(first))
        server[CloudRecords.Field.content] = try CKAsset(fileURL: file(Data("DCMT".utf8) + Data([9, 0]), in: root.appending(path: "Server")))
        let count = engine.saves.count
        let error = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: server])
        await sync.sent(saved: [], failed: [(mine, error)], deleted: [], failedDeletes: [:])
        await sync.received([server], deletions: [])
        #expect(await sync.ledger.systemFields[key(first)] == nil)
        #expect(await sync.ledger.pendingSaves[key(first)] != nil)
        #expect(engine.saves.count == count)
    }

    @Test func pendingWorkIsSentAgainAfterAnArrival() async throws {
        let sync = try make([first])
        await sync.start()
        let engine = try #require(engine)
        let count = engine.saves.count
        try await sync.received([serverRecord(for: first, in: root.appending(path: "Server"))], deletions: [])
        #expect(engine.saves.count == count + 1)
        #expect(engine.saves.last == recordID(first))
    }
}
